import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'library_store.dart';

/// Only unfinished new notes appear in the picker. Edits to an existing
/// note stay with that note and are restored by opening it.
class NewNoteDraft {
  final String id;
  final String? subjectId;
  final String title;
  final DateTime? modified;
  final bool unavailable;

  const NewNoteDraft(
    this.id,
    this.subjectId,
    this.title,
    this.modified, {
    this.unavailable = false,
  });

  static NewNoteDraft _read(String key, String encoded) {
    final data = jsonDecode(encoded) as Map;
    final title = (data['title'] as String? ?? '').trim();
    final body = (data['body'] as String? ?? '').trim();
    final timestamp = data['modified'] as int?;
    return NewNoteDraft(
      key.substring('draft:new:'.length),
      data['subjectId'] as String?,
      title.isNotEmpty ? title : body.split('\n').first,
      timestamp == null ? null : DateTime.fromMillisecondsSinceEpoch(timestamp),
    );
  }
}

extension NoteDrafts on LibraryStore {
  /// A restore confirmation is valid only for the drafts it described.
  Future<String?> draftFingerprint() async {
    final rows = await db.rawQuery(
      "SELECT key,value FROM meta WHERE key GLOB 'draft:*' ORDER BY key",
    );
    if (rows.isEmpty) return null;
    return sha256.convert(utf8.encode(jsonEncode(rows))).toString();
  }

  Future<bool> hasNewDrafts() async => (await db.rawQuery(
    "SELECT 1 FROM meta WHERE key='draft:new' OR key GLOB 'draft:new:*' LIMIT 1",
  )).isNotEmpty;

  Future<List<NewNoteDraft>> newDrafts() => lock.synchronized(() async {
    // Rename the old shared slot without re-encoding its contents. A failed
    // transaction leaves the original recoverable, even on an interrupted upgrade.
    final rows = await db.transaction((tx) async {
      await tx.update(
        'meta',
        {'key': 'draft:new:${uuid.v4()}'},
        where: 'key=?',
        whereArgs: ['draft:new'],
      );
      return tx.query('meta', where: "key GLOB 'draft:new:*'");
    });
    final drafts = <NewNoteDraft>[];
    for (final row in rows) {
      final key = row['key'] as String;
      try {
        drafts.add(NewNoteDraft._read(key, row['value'] as String));
      } catch (_) {
        // Preserve the raw row and keep healthy drafts accessible.
        drafts.add(
          NewNoteDraft(
            key.substring('draft:new:'.length),
            null,
            '',
            null,
            unavailable: true,
          ),
        );
      }
    }
    drafts.sort(
      (a, b) => (b.modified?.millisecondsSinceEpoch ?? 0).compareTo(
        a.modified?.millisecondsSinceEpoch ?? 0,
      ),
    );
    return drafts;
  });
}

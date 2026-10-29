import 'dart:io';
import 'package:crypto/crypto.dart';
import '../../core/library_store.dart';
import '../../core/models.dart';

class ScanDocument {
  const ScanDocument({
    required this.path,
    required this.pages,
    required this.bytes,
    required this.title,
    this.filter = 'original',
  });
  factory ScanDocument.fromMap(Map<String, dynamic> value) {
    final path = value['path'];
    final pages = value['pages'];
    final bytes = value['bytes'];
    if (path is! String ||
        path.isEmpty ||
        pages is! int ||
        pages < 1 ||
        bytes is! int ||
        bytes < 1) {
      throw const FormatException('The saved scan is incomplete; scan again.');
    }
    final created = value['createdAt'];
    final date = created is int && created > 0
        ? DateTime.fromMillisecondsSinceEpoch(created)
        : DateTime.now();
    String two(int v) => '$v'.padLeft(2, '0');
    final fallback =
        'Scan ${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}.${two(date.minute)}.${two(date.second)}';
    final name = value['title'];
    return ScanDocument(
      path: path,
      pages: pages,
      bytes: bytes,
      title: name is String && name.trim().isNotEmpty ? name : fallback,
      filter: value['filter'] == 'bw' ? 'bw' : 'original',
    );
  }
  final String path;
  final int pages;
  final int bytes;
  final String title;
  final String filter;
  String get filename => '$title.pdf';
  ScanDocument named(String name) => ScanDocument(
    path: path,
    pages: pages,
    bytes: bytes,
    title: name,
    filter: filter,
  );
}

String validateScanTitle(String input) {
  final trimmed = input.trim();
  final title = requiredText(
    trimmed.toLowerCase().endsWith('.pdf')
        ? trimmed.substring(0, trimmed.length - 4).trim()
        : trimmed,
    'Document title',
    72,
  );
  if (title.length > 1024 || RegExp(r'[\\/:*?"<>|\x00-\x1f]').hasMatch(title)) {
    throw const FormatException('Remove special filename characters.');
  }
  return title;
}

/// Uses the library's verified copy/duplicate rules. The retained scan remains
/// scanner-owned, so replacing it cannot remove the saved library material.
Future<String> saveScanToSubject(
  LibraryStore store,
  ScanDocument scan,
  String subjectId,
) async {
  final digest = (await sha256.bind(File(scan.path).openRead()).first)
      .toString();
  final imported = await store.importFile(
    IncomingFile(
      path: scan.path,
      name: scan.filename,
      size: scan.bytes,
      type: 'pdf',
    ),
    subjectId: subjectId,
    title: scan.title,
    digest: digest,
  );
  if (imported != null) return imported;
  final existing = await store.materialWithHash(digest, type: 'pdf');
  if (existing == null) {
    throw const FormatException('The saved copy changed; try again.');
  }
  return store.ensureMaterialInSubject(existing.id, subjectId);
}

import 'package:characters/characters.dart';
import 'package:diacritic/diacritic.dart';
import 'dart:convert';

typedef DataRow = Map<String, Object?>;

String countLabel(int count, String noun) =>
    '$count $noun${count == 1 ? '' : 's'}';

void validateNoteDocument(String encoded, String body) {
  if (body.characters.length > 20000) {
    throw const FormatException('Note must be 20,000 characters or fewer.');
  }
  if (encoded.length > 100000) {
    throw const FormatException('This note has too much formatting.');
  }
  final data = jsonDecode(encoded);
  if (data is! Map) throw const FormatException('Invalid note formatting.');
  final spans = data['spans'] ?? [];
  final attachments = data['attachments'] ?? [];
  if (spans is! List ||
      spans.length > 128 ||
      attachments is! List ||
      attachments.length > 100) {
    throw const FormatException('Invalid note formatting or attachments.');
  }
  for (final span in spans) {
    if (span is! Map ||
        span['start'] is! int ||
        span['end'] is! int ||
        (span['start'] as int) < 0 ||
        (span['end'] as int) > body.length ||
        (span['end'] as int) <= (span['start'] as int) ||
        !['bold', 'underline', 'heading', 'highlight'].contains(span['kind'])) {
      throw const FormatException('Invalid note formatting range.');
    }
  }
  for (final a in attachments) {
    if (a is! Map ||
        a['hash'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(a['hash'] as String) ||
        a['name'] is! String ||
        (a['name'] as String).length > 200) {
      throw const FormatException('Invalid note attachment.');
    }
  }
}

String normalize(String text) =>
    removeDiacritics(text).toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
List<String> words(String text) => RegExp(
  r"[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*",
  unicode: true,
).allMatches(normalize(text)).map((m) => m.group(0)!).toList();
String limited(String text, int max) =>
    text.characters.length <= max ? text : '${text.characters.take(max - 1)}…';
String requiredText(String value, String label, int max) {
  final result = value.trim();
  if (result.isEmpty) throw FormatException('$label is required.');
  if (result.characters.length > max) {
    throw FormatException('$label must be $max characters or fewer.');
  }
  return result;
}

class Subject {
  final DataRow data;
  Subject(DataRow data) : data = Map.unmodifiable(data);
  String get id => data['id'] as String;
  String get name => data['name'] as String;
  String get semester => data['semester'] as String? ?? '';
  int get count => data['count'] as int? ?? 0;
  int get noteCount => data['noteCount'] as int? ?? 0;
  int get newCount => data['newCount'] as int? ?? 0;
  String get cover => data['cover'] as String? ?? 'paper';
  String get label => semester.isEmpty ? name : '$name · $semester';
}

/// One row in the library: a PDF, an image or a note.
///
/// Terminology (C1): a library row is a **material**. A **file** is the
/// original on disk — the thing picked from the phone, or the copy that is
/// removed from a subject. "Item" is not used in user-facing copy.
class MaterialItem {
  final DataRow data;
  MaterialItem(DataRow data) : data = Map.unmodifiable(data);
  String get id => data['id'] as String;
  String get subjectId => data['subjectId'] as String;
  String get subjectName => data['subjectName'] as String? ?? '';
  String get title => data['title'] as String;
  String get filename => data['filename'] as String? ?? '';
  String get type => data['type'] as String;
  String get details => data['details'] as String? ?? '';
  String get body => data['body'] as String? ?? '';
  String get document => data['document'] as String? ?? '{}';
  String? get fileId => data['fileId'] as String?;
  String get hash => data['hash'] as String? ?? '';
  int get size => data['size'] as int? ?? 0;
  bool get favorite => data['favorite'] == 1;
  int get added => data['added'] as int;
  int get page => data['page'] as int? ?? 1;
  int get indexed => data['indexed'] as int? ?? 0;
  int get total => data['total'] as int? ?? 0;
  String get state => data['state'] as String? ?? 'queued';
  bool get syncNew => data['syncNew'] == 1;
  String get kind => switch (type) {
    'pdf' => 'PDF',
    'image' => 'Image',
    _ => 'Note',
  };

  /// The same item with another state, for rows whose state is resolved
  /// after the list is drawn (L2).
  MaterialItem withState(String state) =>
      MaterialItem(Map<String, Object?>.from(data)..['state'] = state);
  String get coverage => switch (state) {
    'missing' => 'Unavailable · Tap to relink',
    'complete' => 'Ready — content searchable',
    'indexing' =>
      total > 0 ? '$indexed of $total pages indexed' : 'Indexing text',
    'queued' => 'Waiting to index',
    'partial' => 'Some text searchable',
    'unreadable' => 'No readable text',
    'failed' => 'Text indexing paused. Tap Retry in details.',
    _ => 'Titles and details searchable',
  };
}

/// Counts cover the full library. Only loaded rows are sent to the UI.
typedef IndexProgress = ({
  int total,
  int done,
  int pending,
  List<MaterialItem> files,
});

/// What the text indexer still owes the library.
///
/// "Waiting" is work in progress; "failed" is work that gave up. They are
/// different promises and must not share one count (L3/X7).
class IndexStatus {
  final int waiting;
  final int failed;
  const IndexStatus({this.waiting = 0, this.failed = 0});

  /// True while anything is still queued or being read.
  bool get busy => waiting > 0;

  /// True when something needs a retry before its text is searchable.
  bool get hasFailures => failed > 0;

  bool get isEmpty => waiting == 0 && failed == 0;
}

class SearchHit {
  final List<String> matchedWords;
  final MaterialItem item;
  final String snippet;
  final String source;
  final List<int> pages;
  final String? expanded;
  final bool allTerms;
  final int rank;
  const SearchHit({
    this.matchedWords = const [],
    required this.item,
    required this.snippet,
    required this.source,
    this.pages = const [],
    this.expanded,
    this.allTerms = true,
    this.rank = 0,
  });
}

class SearchResults {
  final List<SearchHit> hits;
  final bool limited;
  const SearchResults(this.hits, {this.limited = false});
}

class SearchFilter {
  final String? subjectId;
  final String? type;
  final bool favorites;
  final int? after;
  final int? before;
  const SearchFilter({
    this.subjectId,
    this.type,
    this.favorites = false,
    this.after,
    this.before,
  });
}

class IncomingFile {
  final String? error;
  final String path;
  final String name;
  final int size;
  final String type;
  const IncomingFile({
    this.error,
    required this.path,
    required this.name,
    required this.size,
    required this.type,
  });
  factory IncomingFile.fromMap(Map<dynamic, dynamic> m) => IncomingFile(
    path: m['path'] as String,
    name: m['name'] as String,
    size: (m['size'] as num).toInt(),
    type: m['type'] as String,
    error: m['error'] as String?,
  );
}

int typoDistance(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final next = <int>[i];
    var minimum = i;
    for (var j = 1; j <= b.length; j++) {
      final deletion = previous[j] + 1;
      final insertion = next[j - 1] + 1;
      final substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final value = [
        deletion,
        insertion,
        substitution,
      ].reduce((x, y) => x < y ? x : y);
      next.add(value);
      if (value < minimum) minimum = value;
    }
    if (minimum > max) return max + 1;
    previous = next;
  }
  return previous.last;
}

String snippetAround(String text, List<String> terms) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final normalized = normalize(flat);
  var position = -1;
  for (final term in terms) {
    final match = normalized.indexOf(term);
    if (match >= 0 && (position < 0 || match < position)) position = match;
  }
  final start = position > 60 ? position - 60 : 0;
  final end = (start + 220).clamp(0, flat.length);
  return '${start > 0 ? '…' : ''}${flat.substring(start, end)}${end < flat.length ? '…' : ''}';
}

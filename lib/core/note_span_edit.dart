const noteSpanKinds = {'bold', 'underline', 'heading', 'highlight'};

/// A styled note is stored as a list of half-open UTF-16 ranges. These helpers
/// keep that list canonical: valid, inside the text, merged, and ordered.
List<Map<String, dynamic>> normalizeNoteSpans(
  Iterable<Map<String, dynamic>> spans,
  int textLength,
) {
  final ranges = <String, List<(int, int)>>{};
  for (final span in spans) {
    final start = span['start'];
    final end = span['end'];
    final kind = span['kind'];
    if (start is! int ||
        end is! int ||
        kind is! String ||
        !noteSpanKinds.contains(kind)) {
      continue;
    }
    final a = start.clamp(0, textLength);
    final b = end.clamp(0, textLength);
    if (b <= a) continue;
    (ranges[kind] ??= []).add((a, b));
  }

  final result = <Map<String, dynamic>>[];
  for (final entry in ranges.entries) {
    final list = entry.value..sort((a, b) => a.$1.compareTo(b.$1));
    var start = list.first.$1;
    var end = list.first.$2;
    for (final range in list.skip(1)) {
      if (range.$1 <= end) {
        if (range.$2 > end) end = range.$2;
      } else {
        result.add({'start': start, 'end': end, 'kind': entry.key});
        start = range.$1;
        end = range.$2;
      }
    }
    result.add({'start': start, 'end': end, 'kind': entry.key});
  }
  result.sort((a, b) {
    final byStart = (a['start'] as int).compareTo(b['start'] as int);
    if (byStart != 0) return byStart;
    final byEnd = (a['end'] as int).compareTo(b['end'] as int);
    if (byEnd != 0) return byEnd;
    return (a['kind'] as String).compareTo(b['kind'] as String);
  });
  return result;
}

/// Whether one kind covers every character in `[start, end)`.
bool noteSpanCovers(
  Iterable<Map<String, dynamic>> spans,
  int start,
  int end,
  String kind,
) {
  if (end <= start) return false;
  var cursor = start;
  final matching =
      spans
          .where((span) => span['kind'] == kind)
          .map((span) => (span['start'] as int, span['end'] as int))
          .toList()
        ..sort((a, b) => a.$1.compareTo(b.$1));
  for (final range in matching) {
    if (range.$2 <= cursor) continue;
    if (range.$1 > cursor) return false;
    if (range.$2 > cursor) cursor = range.$2;
    if (cursor >= end) return true;
  }
  return false;
}

Set<String> noteSpanKindsCovering(
  Iterable<Map<String, dynamic>> spans,
  int start,
  int end,
) {
  if (end <= start) {
    final at = start;
    return {
      for (final span in spans)
        if ((span['start'] as int) <= at && (span['end'] as int) > at)
          span['kind'] as String,
    };
  }
  return {
    for (final kind in noteSpanKinds)
      if (noteSpanCovers(spans, start, end, kind)) kind,
  };
}

/// Adds `kind` when the range is not already fully covered; otherwise removes
/// that kind from the range. Other kinds are left alone and adjacent ranges
/// of the same kind merge.
List<Map<String, dynamic>> toggleNoteSpan(
  Iterable<Map<String, dynamic>> spans, {
  required int start,
  required int end,
  required String kind,
  required int textLength,
}) {
  final a = start.clamp(0, textLength);
  final b = end.clamp(0, textLength);
  if (b <= a) return normalizeNoteSpans(spans, textLength);
  final covered = noteSpanCovers(spans, a, b, kind);
  final result = <Map<String, dynamic>>[];
  for (final span in spans) {
    if (span['kind'] != kind) {
      result.add(Map<String, dynamic>.from(span));
      continue;
    }
    final s = span['start'] as int;
    final e = span['end'] as int;
    if (s < a) result.add({'start': s, 'end': e < a ? e : a, 'kind': kind});
    if (e > b) result.add({'start': s > b ? s : b, 'end': e, 'kind': kind});
  }
  if (!covered) {
    result.add({'start': a, 'end': b, 'kind': kind});
  }
  return normalizeNoteSpans(result, textLength);
}

List<Map<String, dynamic>> removeNoteSpanKind(
  Iterable<Map<String, dynamic>> spans, {
  required String kind,
  required int start,
  required int end,
  required int textLength,
}) {
  final a = start.clamp(0, textLength);
  final b = end.clamp(0, textLength);
  if (b <= a) return normalizeNoteSpans(spans, textLength);
  final result = <Map<String, dynamic>>[];
  for (final span in spans) {
    if (span['kind'] != kind) {
      result.add(Map<String, dynamic>.from(span));
      continue;
    }
    final s = span['start'] as int;
    final e = span['end'] as int;
    if (s < a) result.add({'start': s, 'end': e < a ? e : a, 'kind': kind});
    if (e > b) result.add({'start': s > b ? s : b, 'end': e, 'kind': kind});
  }
  return normalizeNoteSpans(result, textLength);
}

/// Removes every character style from `[start, end)` while preserving styles
/// on the text around it.
List<Map<String, dynamic>> clearNoteSpans(
  Iterable<Map<String, dynamic>> spans, {
  required int start,
  required int end,
  required int textLength,
}) {
  final a = start.clamp(0, textLength);
  final b = end.clamp(0, textLength);
  if (b <= a) return normalizeNoteSpans(spans, textLength);
  final result = <Map<String, dynamic>>[];
  for (final span in spans) {
    final s = span['start'] as int;
    final e = span['end'] as int;
    final kind = span['kind'] as String;
    if (s < a) result.add({'start': s, 'end': e < a ? e : a, 'kind': kind});
    if (e > b) result.add({'start': s > b ? s : b, 'end': e, 'kind': kind});
  }
  return normalizeNoteSpans(result, textLength);
}

/// The whole paragraph(s) touched by a selection. A selection ending exactly
/// at the start of the next line does not include that line.
(int, int) noteLineRange(String text, int start, int end) {
  final a = start.clamp(0, text.length);
  final b = end.clamp(0, text.length);
  final first = a == 0 ? 0 : text.lastIndexOf('\n', a - 1) + 1;
  final probe = b > a ? b - 1 : a;
  final newline = text.indexOf('\n', probe);
  return (first, newline < 0 ? text.length : newline);
}

/// Transforms UTF-16 style intervals through one replacement. Insertions at either
/// edge stay outside a span; insertions inside inherit its formatting.
List<Map<String, dynamic>> transformNoteSpans(
  List<Map<String, dynamic>> spans, {
  required int start,
  required int oldEnd,
  required int newEnd,
  required int textLength,
}) {
  final delta = newEnd - oldEnd;
  return spans
      .map((span) {
        final a = span['start'] as int;
        final b = span['end'] as int;
        final left = a < start
            ? a
            : a >= oldEnd
            ? a + delta
            : start;
        final right = b <= start
            ? b
            : b >= oldEnd
            ? b + delta
            : newEnd;
        return {
          ...span,
          'start': left.clamp(0, textLength),
          'end': right.clamp(0, textLength),
        };
      })
      .where((span) => (span['end'] as int) > (span['start'] as int))
      .toList();
}

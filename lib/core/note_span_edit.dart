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

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/note_span_edit.dart';

class NoteTextController extends TextEditingController {
  List<Map<String, dynamic>> spans = [];
  String previous = '';
  bool _restoring = false;

  NoteTextController() {
    addListener(adjust);
  }

  void adjust() {
    if (_restoring) return;
    final next = text;
    if (next == previous) return;
    var start = 0;
    while (start < next.length &&
        start < previous.length &&
        next[start] == previous[start]) {
      start++;
    }
    var oldEnd = previous.length, newEnd = next.length;
    while (oldEnd > start &&
        newEnd > start &&
        previous[oldEnd - 1] == next[newEnd - 1]) {
      oldEnd--;
      newEnd--;
    }
    spans = transformNoteSpans(
      spans,
      start: start,
      oldEnd: oldEnd,
      newEnd: newEnd,
      textLength: next.length,
    );
    previous = next;
  }

  void load(String text, Iterable<Map<String, dynamic>> loaded) {
    _restoring = true;
    value = TextEditingValue(
      text: text,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _restoring = false;
    previous = text;
    spans = normalizeNoteSpans(loaded, text.length);
    notifyListeners();
  }

  void restore(
    String text,
    Iterable<Map<String, dynamic>> restored,
    TextSelection selection,
  ) {
    _restoring = true;
    value = TextEditingValue(text: text, selection: selection);
    _restoring = false;
    previous = text;
    spans = normalizeNoteSpans(restored, text.length);
    notifyListeners();
  }

  void refreshStyles() => notifyListeners();

  Set<String> get activeStyles {
    final start = selection.start < 0 ? 0 : selection.start;
    final end = selection.start < 0 ? 0 : selection.end;
    final kinds = noteSpanKindsCovering(spans, start, end);
    final (lineStart, lineEnd) = noteLineRange(text, start, end);
    if (noteSpanCovers(spans, lineStart, lineEnd, 'heading')) {
      kinds.add('heading');
    }
    return kinds;
  }

  bool toggleStyle(String kind) {
    final start = math.min(selection.start, selection.end);
    final end = math.max(selection.start, selection.end);
    if (start < 0) return false;
    if (kind == 'heading') {
      final (a, b) = noteLineRange(text, start, end);
      if (b <= a) return false;
      spans = toggleNoteSpan(
        spans,
        start: a,
        end: b,
        kind: kind,
        textLength: text.length,
      );
    } else {
      if (end <= start) return false;
      spans = toggleNoteSpan(
        spans,
        start: start,
        end: end,
        kind: kind,
        textLength: text.length,
      );
    }
    notifyListeners();
    return true;
  }

  bool removeHeading() {
    final start = math.min(selection.start, selection.end);
    final end = math.max(selection.start, selection.end);
    if (start < 0) return false;
    final (lineStart, lineEnd) = noteLineRange(text, start, end);
    if (lineEnd <= lineStart) return false;
    final next = removeNoteSpanKind(
      spans,
      kind: 'heading',
      start: lineStart,
      end: lineEnd,
      textLength: text.length,
    );
    if (next.length == spans.length &&
        next.every(
          (span) => spans.any(
            (old) =>
                old['start'] == span['start'] &&
                old['end'] == span['end'] &&
                old['kind'] == span['kind'],
          ),
        )) {
      return false;
    }
    spans = next;
    notifyListeners();
    return true;
  }

  bool clearSelection() {
    final start = math.min(selection.start, selection.end);
    final end = math.max(selection.start, selection.end);
    if (start < 0) return false;
    final (lineStart, lineEnd) = noteLineRange(text, start, end);
    final clearStart = end > start ? start : lineStart;
    final clearEnd = end > start ? end : lineEnd;
    final stylesChanged =
        clearEnd > clearStart &&
        spans.any(
          (span) =>
              (span['start'] as int) < clearEnd &&
              (span['end'] as int) > clearStart,
        );
    spans = clearNoteSpans(
      spans,
      start: clearStart,
      end: clearEnd,
      textLength: text.length,
    );
    final prefixesChanged = _rewritePrefixes(lineStart, lineEnd, null);
    if (stylesChanged && !prefixesChanged) notifyListeners();
    return stylesChanged || prefixesChanged;
  }

  static final _prefix = RegExp(r'^(?:\u2022 |\u2610 |\u2611 |\d+\. )');
  static final _number = RegExp(r'^(\d+)\. ');

  static String? _kind(String line) {
    if (_number.hasMatch(line)) return '1. ';
    if (line.startsWith('\u2022 ')) return '\u2022 ';
    if (line.startsWith('\u2610 ') || line.startsWith('\u2611 ')) {
      return '\u2610 ';
    }
    return null;
  }

  String? get activePrefix {
    if (!selection.isValid) return null;
    final (a, b) = noteLineRange(text, selection.start, selection.end);
    final lines = text.substring(a, b).split('\n');
    final first = _kind(lines.first);
    return first != null && lines.skip(1).every((line) => _kind(line) == first)
        ? first
        : null;
  }

  bool isPrefixActive(String prefix) => activePrefix == prefix;

  bool toggleLinePrefix(String prefix) {
    final (start, end) = noteLineRange(
      text,
      selection.isValid ? selection.start : text.length,
      selection.isValid ? selection.end : text.length,
    );
    return _rewritePrefixes(start, end, prefix);
  }

  /// Publish one edit, even for a selection spanning hundreds of lines.
  /// Offsets refer to the original UTF-16 text until the final assignment.
  bool _rewritePrefixes(int start, int end, String? prefix) {
    final lines = text.substring(start, end).split('\n');
    final remove =
        prefix == null || lines.every((line) => _kind(line) == prefix);
    var number = 1;
    if (!remove && prefix == '1. ' && start > 0) {
      final previousStart = start < 2
          ? 0
          : text.lastIndexOf('\n', start - 2) + 1;
      final match = _number.firstMatch(
        text.substring(previousStart, start - 1),
      );
      if (match != null) number = (int.tryParse(match[1]!) ?? 0) + 1;
    }
    final edits = <({int at, int oldEnd, int newStart, int newEnd})>[];
    final out = StringBuffer();
    var at = start;
    for (final line in lines) {
      if (at != start) out.write('\n');
      final old = _prefix.firstMatch(line)?.group(0) ?? '';
      final marker = remove
          ? ''
          : (line.trim().isEmpty && lines.length > 1) ||
                (prefix == '\u2610 ' && old == '\u2611 ')
          ? old
          : prefix == '1. '
          ? '${number++}. '
          : prefix;
      if (marker != old) {
        final newStart = start + out.length;
        edits.add((
          at: at,
          oldEnd: at + old.length,
          newStart: newStart,
          newEnd: newStart + marker.length,
        ));
      }
      out
        ..write(marker)
        ..write(line.substring(old.length));
      at += line.length + 1;
    }
    if (edits.isEmpty) return false;

    int mapOffset(int offset, {bool trailing = false}) {
      var lo = 0, hi = edits.length;
      while (lo < hi) {
        final mid = (lo + hi) ~/ 2;
        if (edits[mid].at <= offset) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      if (lo == 0) return offset;
      final edit = edits[lo - 1];
      if (trailing && offset == edit.at) return edit.newStart;
      if (offset < edit.oldEnd) return trailing ? edit.newEnd : edit.newStart;
      return offset + edit.newEnd - edit.oldEnd;
    }

    final next = text.replaceRange(start, end, out.toString());
    final updated = <Map<String, dynamic>>[
      for (final span in spans)
        {
          ...span,
          'start': mapOffset(span['start'] as int),
          'end': mapOffset(span['end'] as int, trailing: true),
        },
    ];
    final nextSelection = selection.isValid
        ? selection.copyWith(
            baseOffset: mapOffset(selection.baseOffset),
            extentOffset: mapOffset(selection.extentOffset),
          )
        : TextSelection.collapsed(offset: start + out.length);
    previous = next;
    spans = normalizeNoteSpans(updated, next.length);
    value = TextEditingValue(text: next, selection: nextSelection);
    return true;
  }

  TextSelection? wordAt(int offset) {
    if (text.isEmpty) return null;
    var at = offset.clamp(0, text.length);
    if (at == text.length) at--;
    if (RegExp(r'\s').hasMatch(text[at]) && at > 0) at--;
    if (RegExp(r'\s').hasMatch(text[at])) return null;
    var start = at;
    while (start > 0 && !RegExp(r'\s').hasMatch(text[start - 1])) {
      start--;
    }
    var end = at + 1;
    while (end < text.length && !RegExp(r'\s').hasMatch(text[end])) {
      end++;
    }
    return TextSelection(baseOffset: start, extentOffset: end);
  }

  static Color highlightFill(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? const Color(0xff5a451c)
      : const Color(0xfffbe3b2);

  static Color highlightInk(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? const Color(0xfff4f1eb)
      : const Color(0xff191817);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final composing = withComposing && value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;
    return rangeSpan(
      0,
      text.length,
      style: style,
      composing: composing,
      highlightFill: highlightFill(scheme),
      highlightInk: highlightInk(scheme),
    );
  }

  TextSpan rangeSpan(
    int start,
    int end, {
    TextStyle? style,
    TextRange composing = TextRange.empty,
    Color? highlightFill,
    Color? highlightInk,
  }) {
    final boundaries = <int>{start, end};
    for (final span in spans) {
      boundaries.add((span['start'] as int).clamp(start, end));
      boundaries.add((span['end'] as int).clamp(start, end));
    }
    if (composing.isValid && !composing.isCollapsed) {
      boundaries.add(composing.start.clamp(start, end));
      boundaries.add(composing.end.clamp(start, end));
    }
    final sorted = boundaries.toList()..sort();
    return TextSpan(
      style: style,
      children: [
        for (var i = 0; i < sorted.length - 1; i++)
          TextSpan(
            text: text.substring(sorted[i], sorted[i + 1]),
            style: spanStyle(
              sorted[i],
              sorted[i + 1],
              composing: composing,
              highlightFill: highlightFill,
              highlightInk: highlightInk,
            ),
          ),
      ],
    );
  }

  TextStyle spanStyle(
    int a,
    int b, {
    TextRange composing = TextRange.empty,
    Color? highlightFill,
    Color? highlightInk,
  }) {
    final kinds = spans
        .where(
          (span) => (span['start'] as int) <= a && (span['end'] as int) >= b,
        )
        .map((span) => span['kind'])
        .toSet();
    final isComposing =
        composing.isValid &&
        !composing.isCollapsed &&
        composing.start < b &&
        composing.end > a;
    return TextStyle(
      fontWeight: kinds.contains('bold') || kinds.contains('heading')
          ? FontWeight.w700
          : null,
      fontSize: kinds.contains('heading') ? 22 : null,
      decoration: kinds.contains('underline') || isComposing
          ? TextDecoration.underline
          : null,
      backgroundColor: kinds.contains('highlight') ? highlightFill : null,
      color: kinds.contains('highlight') ? highlightInk : null,
    );
  }
}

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
    if (end > start) {
      spans = clearNoteSpans(
        spans,
        start: start,
        end: end,
        textLength: text.length,
      );
    } else {
      spans = clearNoteSpans(
        spans,
        start: lineStart,
        end: lineEnd,
        textLength: text.length,
      );
    }
    notifyListeners();
    return _stripPrefixes(lineStart, lineEnd);
  }

  bool isPrefixActive(String prefix) {
    final start = selection.start < 0 ? 0 : selection.start;
    final end = selection.start < 0 ? 0 : selection.end;
    final (lineStart, lineEnd) = noteLineRange(text, start, end);
    final lines = text.substring(lineStart, lineEnd).split('\n');
    if (lines.isEmpty) return false;
    return lines.every(
      (line) => prefix == '1. '
          ? RegExp(r'^\d+\. ').hasMatch(line)
          : line.startsWith(prefix),
    );
  }

  bool toggleLinePrefix(String prefix) {
    final start = selection.start < 0 ? text.length : selection.start;
    final end = selection.start < 0 ? text.length : selection.end;
    final (lineStart, lineEnd) = noteLineRange(text, start, end);
    final lines = text.substring(lineStart, lineEnd).split('\n');
    final remove = lines.every(
      (line) => prefix == '1. '
          ? RegExp(r'^\d+\. ').hasMatch(line)
          : line.startsWith(prefix),
    );
    var number = 1;
    if (prefix == '1. ' && lineStart > 0) {
      final before = text.substring(0, lineStart - 1).split('\n').last;
      final match = RegExp(r'^(\d+)\. ').firstMatch(before);
      if (match != null) number = int.parse(match.group(1)!) + 1;
    }

    final strip = RegExp(r'^(?:• |☐ |☑ |\d+\. )');
    final replacements = <(int, String, String)>[];
    var at = lineStart;
    var changed = false;
    for (final line in lines) {
      final clean = line.replaceFirst(strip, '');
      final usable = line.trim().isNotEmpty || (lines.length == 1 && !remove);
      final next = remove
          ? clean
          : usable
          ? '${prefix == '1. ' ? '${number++}. ' : prefix}$clean'
          : line;
      if (next != line) changed = true;
      replacements.add((at, line, next));
      at += line.length + 1;
    }
    if (!changed) return false;

    var delta = 0;
    for (final (offset, line, replacement) in replacements.reversed) {
      value = TextEditingValue(
        text: text.replaceRange(offset, offset + line.length, replacement),
        selection: TextSelection.collapsed(offset: offset + replacement.length),
      );
      delta += replacement.length - line.length;
    }
    selection = TextSelection.collapsed(
      offset: (lineEnd + delta).clamp(0, text.length),
    );
    notifyListeners();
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

  bool _stripPrefixes(int start, int end) {
    final lines = text.substring(start, end).split('\n');
    final strip = RegExp(r'^(?:• |☐ |☑ |\d+\. )');
    var changed = false;
    final replacements = <(int, String, String)>[];
    var at = start;
    for (final line in lines) {
      final next = line.replaceFirst(strip, '');
      if (next != line) changed = true;
      replacements.add((at, line, next));
      at += line.length + 1;
    }
    if (!changed) return false;
    for (final (offset, line, replacement) in replacements.reversed) {
      value = TextEditingValue(
        text: text.replaceRange(offset, offset + line.length, replacement),
        selection: TextSelection.collapsed(offset: offset + replacement.length),
      );
    }
    return true;
  }
}

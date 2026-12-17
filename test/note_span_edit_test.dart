import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/core/note_span_edit.dart';
import 'package:study_library/ui/note_editor.dart';

void main() {
  void edit(
    String before,
    String after,
    int start,
    int end,
    List<Map<String, dynamic>> expected,
  ) {
    final controller = NoteTextController()..text = before;
    controller.spans = [
      {'start': start, 'end': end, 'kind': 'bold'},
    ];
    controller.value = TextEditingValue(
      text: after,
      selection: TextSelection.collapsed(offset: after.length),
    );
    expect(controller.spans, expected);
    controller.dispose();
  }

  List<Map<String, dynamic>> span(int start, int end) => [
    {'start': start, 'end': end, 'kind': 'bold'},
  ];

  test('deleting across the left edge preserves surviving style', () {
    edit('abcdef', 'def', 2, 5, span(0, 2));
  });
  test('deleting across the right edge preserves surviving style', () {
    edit('abcdef', 'abc', 2, 5, span(2, 3));
  });
  test('deletion inside span joins remaining styled text', () {
    edit('abcdef', 'abef', 1, 5, span(1, 3));
    edit('abcdef', 'af', 1, 5, []);
  });
  test('replacement overlaps and internal paste preserve intervals', () {
    edit('abcdef', 'aXYef', 2, 5, span(1, 4));
    edit('abcdef', 'abcXYdef', 2, 5, span(2, 7));
  });
  test('edge insertions stay outside style', () {
    edit('abcdef', 'abXcdef', 2, 5, span(3, 6));
    edit('abcdef', 'abcdeXf', 2, 5, span(2, 5));
  });
  test('UTF-16 surrogate offsets and composing updates remain valid', () {
    edit('a😀bcd', 'bcd', 3, 5, span(0, 2));
    final controller = NoteTextController()..text = 'abcdef';
    controller.spans = span(2, 5);
    controller.value = const TextEditingValue(
      text: 'def',
      composing: TextRange(start: 0, end: 2),
    );
    expect(controller.spans, span(0, 2));
    controller.dispose();
  });

  test('span helpers normalize, cover, toggle and clear ranges', () {
    final spans = normalizeNoteSpans([
      {'start': -2, 'end': 2, 'kind': 'bold'},
      {'start': 2, 'end': 5, 'kind': 'bold'},
      {'start': 1, 'end': 3, 'kind': 'highlight'},
      {'start': 8, 'end': 12, 'kind': 'underline'},
      {'start': 0, 'end': 0, 'kind': 'bold'},
      {'start': 1, 'end': 2, 'kind': 'unknown'},
    ], 10);
    expect(spans, [
      {'start': 0, 'end': 5, 'kind': 'bold'},
      {'start': 1, 'end': 3, 'kind': 'highlight'},
      {'start': 8, 'end': 10, 'kind': 'underline'},
    ]);

    final adjacent = [
      {'start': 0, 'end': 2, 'kind': 'bold'},
      {'start': 2, 'end': 5, 'kind': 'bold'},
    ];
    expect(noteSpanCovers(adjacent, 0, 5, 'bold'), isTrue);
    expect(noteSpanCovers(adjacent, 0, 6, 'bold'), isFalse);
    expect(noteSpanKindsCovering(adjacent, 2, 2), {'bold'});
    expect(noteSpanKindsCovering(adjacent, 5, 5), isEmpty);

    final cut = toggleNoteSpan(
      adjacent,
      start: 2,
      end: 4,
      kind: 'bold',
      textLength: 5,
    );
    expect(cut, [
      {'start': 0, 'end': 2, 'kind': 'bold'},
      {'start': 4, 'end': 5, 'kind': 'bold'},
    ]);
    final joined = toggleNoteSpan(
      cut,
      start: 2,
      end: 4,
      kind: 'bold',
      textLength: 5,
    );
    expect(joined, [
      {'start': 0, 'end': 5, 'kind': 'bold'},
    ]);

    final cleared = clearNoteSpans(
      [
        {'start': 1, 'end': 4, 'kind': 'bold'},
        {'start': 2, 'end': 5, 'kind': 'highlight'},
      ],
      start: 2,
      end: 3,
      textLength: 6,
    );
    expect(cleared, [
      {'start': 1, 'end': 2, 'kind': 'bold'},
      {'start': 3, 'end': 4, 'kind': 'bold'},
      {'start': 3, 'end': 5, 'kind': 'highlight'},
    ]);
  });

  test('line ranges treat a selection ending at the next line start', () {
    const text = 'one\ntwo\nthree';
    expect(noteLineRange(text, 0, 0), (0, 3));
    expect(noteLineRange(text, 4, 4), (4, 7));
    expect(noteLineRange(text, 0, 8), (0, 7));
    expect(noteLineRange(text, 11, 11), (8, 13));
  });

  test(
    'multi-line formatting publishes one edit and keeps styled selections',
    () {
      final c = NoteTextController();
      addTearDown(c.dispose);
      final original = List.filled(200, 'abc').join('\n');
      c.load(original, [
        {'start': 0, 'end': 3, 'kind': 'bold'},
        {'start': 4, 'end': 7, 'kind': 'underline'},
      ]);
      c.selection = TextSelection(baseOffset: original.length, extentOffset: 0);
      var edits = 0;
      c.addListener(() => edits++);
      expect(c.toggleLinePrefix('1. '), isTrue);
      expect(edits, 1);
      expect(c.text, endsWith('200. abc'));
      expect(c.selection.baseOffset, c.text.length);
      expect(c.selection.extentOffset, 3);
      expect(c.spans.first['start'], 3);
      expect(c.spans.last['start'], 10);
      expect(c.toggleLinePrefix('1. '), isTrue);
      expect(edits, 2);
      expect(c.text, original);
      expect(c.spans.last['start'], 4);
      expect(c.selection.extentOffset, 0);
    },
  );

  test('checklist formatting keeps completed items and caret position', () {
    final c = NoteTextController()..text = '\u2611 Done\nMore';
    addTearDown(c.dispose);
    c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    c.toggleLinePrefix('\u2610 ');
    expect(c.text, '\u2611 Done\n\u2610 More');
    expect(c.activePrefix, '\u2610 ');
    c.selection = const TextSelection.collapsed(offset: 11);
    c.toggleLinePrefix('1. ');
    expect(c.selection.extentOffset, 12);
  });

  test('controller styles, prefixes, active states and word ranges', () {
    final c = NoteTextController()..text = 'One\nTwo';
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
    expect(c.toggleLinePrefix('1. '), isTrue);
    expect(c.text, '1. One\n2. Two');
    expect(c.isPrefixActive('1. '), isTrue);
    c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    expect(c.isPrefixActive('1. '), isTrue);
    expect(c.toggleLinePrefix('1. '), isTrue);
    expect(c.text, 'One\nTwo');

    c.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
    expect(c.toggleLinePrefix('• '), isTrue);
    expect(c.text, '• One\n• Two');

    c
      ..text = 'Hello world'
      ..selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    expect(c.toggleStyle('bold'), isTrue);
    expect(c.toggleStyle('highlight'), isTrue);
    expect(c.activeStyles, containsAll(['bold', 'highlight']));
    c.selection = const TextSelection.collapsed(offset: 4);
    expect(c.activeStyles, containsAll(['bold', 'highlight']));
    c.selection = const TextSelection.collapsed(offset: 8);
    expect(c.activeStyles, isNot(contains('bold')));

    c
      ..text = 'Title\nBody'
      ..spans = []
      ..selection = const TextSelection.collapsed(offset: 0);
    expect(c.toggleStyle('heading'), isTrue);
    expect(c.spans, [
      {'start': 0, 'end': 5, 'kind': 'heading'},
    ]);
    expect(c.activeStyles, contains('heading'));
    expect(c.toggleStyle('heading'), isTrue);
    expect(c.spans, isEmpty);

    c.text = 'safe state';
    expect(c.wordAt(1), const TextSelection(baseOffset: 0, extentOffset: 4));
    expect(c.wordAt(4), const TextSelection(baseOffset: 0, extentOffset: 4));
    expect(c.wordAt(5), const TextSelection(baseOffset: 5, extentOffset: 10));
    c.dispose();
  });

  test('clear removes line prefixes as well as inline styles', () {
    final c = NoteTextController()..text = '• One\ntwo';
    c.spans = [
      {'start': 2, 'end': 5, 'kind': 'bold'},
    ];
    c.selection = const TextSelection.collapsed(offset: 2);
    expect(c.clearSelection(), isTrue);
    expect(c.text, 'One\ntwo');
    expect(c.spans, isEmpty);
    c.dispose();
  });

  test('clear reports a span-only mutation for a partial selection', () {
    final c = NoteTextController();
    addTearDown(c.dispose);
    c.load('abcdef', [
      {'start': 0, 'end': 6, 'kind': 'bold'},
    ]);
    c.selection = const TextSelection(baseOffset: 2, extentOffset: 4);
    expect(c.clearSelection(), isTrue);
    expect(c.text, 'abcdef');
    expect(c.spans, [
      {'start': 0, 'end': 2, 'kind': 'bold'},
      {'start': 4, 'end': 6, 'kind': 'bold'},
    ]);
    expect(c.clearSelection(), isFalse);
  });

  test(
    'collapsed clear removes paragraph styles and reports no-op accurately',
    () {
      final c = NoteTextController();
      addTearDown(c.dispose);
      c.load('Title\nBody', [
        {'start': 0, 'end': 5, 'kind': 'heading'},
        {'start': 6, 'end': 10, 'kind': 'underline'},
      ]);
      c.selection = const TextSelection.collapsed(offset: 2);
      expect(c.clearSelection(), isTrue);
      expect(c.spans, [
        {'start': 6, 'end': 10, 'kind': 'underline'},
      ]);
      expect(c.clearSelection(), isFalse);
    },
  );

  test('clear still removes prefixes when spans are absent', () {
    final c = NoteTextController();
    addTearDown(c.dispose);
    c.load('1. One\n2. Two', const []);
    c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    expect(c.clearSelection(), isTrue);
    expect(c.text, 'One\nTwo');
    expect(c.spans, isEmpty);
    expect(c.clearSelection(), isFalse);
  });

  test('clear on an empty paragraph preserves a spanning style as a no-op', () {
    final c = NoteTextController();
    addTearDown(c.dispose);
    const span = {'start': 0, 'end': 8, 'kind': 'bold'};
    c.load('One\n\nTwo', [span]);
    c.selection = const TextSelection.collapsed(offset: 4);
    expect(c.clearSelection(), isFalse);
    expect(c.spans, [span]);
  });
}

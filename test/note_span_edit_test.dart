import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
}

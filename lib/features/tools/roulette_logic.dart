import 'dart:math';
import 'package:characters/characters.dart';

List<String> rouletteNames(String text) {
  final names = text
      .split('\n')
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  if (names.length < 2) {
    throw const FormatException('Enter at least two names, one per line.');
  }
  if (names.length > 24) throw const FormatException('Use up to 24 players.');
  if (names.any((name) => name.characters.length > 32)) {
    throw const FormatException('Keep each name within 32 characters.');
  }
  return List.unmodifiable(names);
}

double rouletteLanding(double current, int count, int winner) {
  final target = (2 * pi - (winner + .5) * 2 * pi / count) % (2 * pi);
  return current +
      5 * 2 * pi +
      (target - current % (2 * pi) + 2 * pi) % (2 * pi);
}

/// One immutable draw. The animation never participates in selection.
class RouletteDraw<T> {
  RouletteDraw._(this.participants, this.winnerIndex);

  factory RouletteDraw.choose(Iterable<T> participants, Random random) {
    final entries = List<T>.unmodifiable(participants);
    if (entries.length < 2) {
      throw ArgumentError('A draw needs at least two participants.');
    }
    return RouletteDraw._(entries, random.nextInt(entries.length));
  }

  final List<T> participants;
  final int winnerIndex;
  T get winner => participants[winnerIndex];
}

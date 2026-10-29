import 'dart:math';

/// Original, locally authored words; no network or downloaded packs.
const imposterWords = <String, List<String>>{
  'Food': [
    'Mango',
    'Pizza',
    'Popcorn',
    'Noodles',
    'Biryani',
    'Pancake',
    'Coconut',
    'Sandwich',
    'Watermelon',
    'Chocolate',
    'Yogurt',
    'Lemon',
    'Samosa',
    'Omelette',
    'Ice cream',
    'Honey',
    'Fries',
    'Dumpling',
    'Cereal',
    'Pickle',
    'Cupcake',
    'Peanut',
    'Kebab',
    'Milkshake',
  ],
  'Places': [
    'Library',
    'Beach',
    'Airport',
    'Museum',
    'Kitchen',
    'Stadium',
    'Garden',
    'Bakery',
    'Cinema',
    'Classroom',
    'Market',
    'Playground',
    'Train station',
    'Hospital',
    'Farm',
    'Hotel',
    'Bridge',
    'Harbour',
    'Bookshop',
    'Swimming pool',
    'Rooftop',
    'Café',
    'Workshop',
    'Bus stop',
  ],
  'Everyday': [
    'Umbrella',
    'Backpack',
    'Bicycle',
    'Pencil',
    'Mirror',
    'Headphones',
    'Key',
    'Candle',
    'Notebook',
    'Clock',
    'Camera',
    'Kettle',
    'Scissors',
    'Wallet',
    'Sunglasses',
    'Helmet',
    'Ladder',
    'Stapler',
    'Toothbrush',
    'Suitcase',
    'Remote control',
    'Charger',
    'Spoon',
    'Torch',
  ],
  'Nature': [
    'Mountain',
    'River',
    'Desert',
    'Rainbow',
    'Butterfly',
    'Thunder',
    'Forest',
    'Snowflake',
    'Sunflower',
    'Dolphin',
    'Volcano',
    'Moon',
    'Waterfall',
    'Turtle',
    'Cactus',
    'Ocean',
    'Cloud',
    'Pebble',
    'Eagle',
    'Bamboo',
    'Octopus',
    'Pinecone',
    'Glacier',
    'Firefly',
  ],
};

class ImposterRound {
  ImposterRound._(this.players, this.imposterIndex, this.word, this.category);

  factory ImposterRound.create({
    required List<String> players,
    required Random random,
    String? category,
    String? previousWord,
    Iterable<String> excludedWords = const [],
  }) {
    if (players.length < 3 || players.length > 12) {
      throw ArgumentError('Use 3–12 players.');
    }
    if (category != null && !imposterWords.containsKey(category)) {
      throw ArgumentError.value(category, 'category');
    }
    final pool = <(String, String)>[
      for (final entry in imposterWords.entries)
        if (category == null || entry.key == category)
          for (final word in entry.value)
            if (word != previousWord) (entry.key, word),
    ];
    final excluded = excludedWords.toSet();
    final fresh = pool.where((entry) => !excluded.contains(entry.$2)).toList();
    final words = fresh.isEmpty ? pool : fresh;
    final chosen = words[random.nextInt(words.length)];
    return ImposterRound._(
      List.unmodifiable(players),
      random.nextInt(players.length),
      chosen.$2,
      chosen.$1,
    );
  }

  final List<String> players;
  final int imposterIndex;
  final String word;
  final String category;

  /// Call only after the player deliberately reveals their role.
  String roleFor(int player) => player == imposterIndex ? 'Imposter' : word;
}

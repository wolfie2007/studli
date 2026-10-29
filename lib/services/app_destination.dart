/// Destination names are durable; the old lastTab numbers are read only.
enum AppDestination {
  library('Library', 'tab_scroll_0'),
  favourites('Favourites', 'tab_scroll_2'),
  tools('Tools', 'tools_scroll'),
  settings('Settings', 'tab_scroll_3');

  const AppDestination(this.label, this.scrollRestorationKey);
  final String label;
  final String scrollRestorationKey;

  static AppDestination fromSettings(Map<String, Object?> settings) {
    final saved = settings['lastDestination'];
    for (final destination in values) {
      if (destination.name == saved) return destination;
    }
    // v1: Library, Search, Favorites, Settings. Never write the new order
    // into lastTab: an old backup or older app still understands that key.
    return switch (settings['lastTab']) {
      2 => favourites,
      3 => AppDestination.settings,
      _ => library,
    };
  }
}

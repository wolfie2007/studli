/// Canonical public URI grammar. Legacy spellings remain readable for widgets
/// installed before v2. Parsing never performs a mutation.
class StudliRoute {
  final Uri uri;
  const StudliRoute._(this.uri);
  static StudliRoute? parse(String raw) {
    final parsed = Uri.tryParse(raw);
    if (parsed == null ||
        parsed.scheme != 'studli' ||
        parsed.host != 'app' ||
        parsed.userInfo.isNotEmpty ||
        parsed.hasPort ||
        parsed.hasFragment) {
      return null;
    }
    var path = parsed.path;
    if (path == '/notes/new') path = '/note/new';
    if (path == '/files/add') path = '/import';
    final segments = Uri(path: path).pathSegments;
    if (segments.any(
      (s) => s.isEmpty || s.length > 256 || s.contains('/') || s.contains('\\'),
    )) {
      return null;
    }
    const roots = [
      'library',
      'search',
      'favorites',
      'tools',
      'settings',
      'import',
      'timetable',
    ];
    final root =
        segments.isEmpty ||
        (segments.length == 1 && roots.contains(segments.first));
    final detail =
        segments.length == 2 &&
        (['subject', 'file', 'exam'].contains(segments.first) ||
            (segments.first == 'note' && segments.last == 'new') ||
            (segments.first == 'timetable' && segments.last == 'import'));
    if (!root && !detail) return null;
    return StudliRoute._(parsed.replace(path: path));
  }
}

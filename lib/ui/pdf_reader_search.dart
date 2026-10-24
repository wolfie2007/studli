/// One navigation order for native text occurrences and OCR-only page hits.
class ReaderSearchMatch {
  final int page;
  final int? nativeIndex;
  const ReaderSearchMatch(this.page, {this.nativeIndex});
}

List<ReaderSearchMatch> readerSearchMatches(
  Iterable<int> nativePages,
  Iterable<int> indexedPages,
) {
  final matches = <ReaderSearchMatch>[];
  final nativePageSet = <int>{};
  var index = 0;
  for (final page in nativePages) {
    matches.add(ReaderSearchMatch(page, nativeIndex: index++));
    nativePageSet.add(page);
  }
  for (final page in indexedPages.toSet()) {
    if (!nativePageSet.contains(page)) matches.add(ReaderSearchMatch(page));
  }
  matches.sort((a, b) {
    final order = a.page.compareTo(b.page);
    return order != 0
        ? order
        : (a.nativeIndex ?? 0).compareTo(b.nativeIndex ?? 0);
  });
  return matches;
}

// Both search sources use a literal phrase, ignoring case. Do not turn indexed
// matching into unordered tokens or substrings of separate words.
bool readerPhraseMatches(String text, String query) =>
    text.toLowerCase().contains(query.trim().toLowerCase());

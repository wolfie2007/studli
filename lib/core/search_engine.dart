import 'dart:isolate';

import 'library_store.dart';
import 'models.dart';

class SearchCanceled implements Exception {
  const SearchCanceled();
}

class SearchEngine {
  final LibraryStore store;
  SearchEngine(this.store);

  Future<SearchResults> search(
    String query, {
    SearchFilter filter = const SearchFilter(),
    int limit = 30,
    int offset = 0,
    bool? typoTolerance,
    bool exactOnly = false,
    bool Function()? isCanceled,
  }) async {
    void checkCanceled() {
      if (isCanceled?.call() ?? false) throw const SearchCanceled();
    }

    checkCanceled();
    final unique = words(query).toSet();
    if (exactOnly && unique.length > 12) {
      throw const FormatException(
        'Use up to 12 different words for exact search.',
      );
    }
    final terms = unique.take(12).toList();
    if (terms.isEmpty) return const SearchResults([]);
    var truncated = false;
    final expansions = <String, List<String>>{};
    final fuzzy = <String, String>{};
    for (final term in terms) {
      checkCanceled();
      if (exactOnly) {
        expansions[term] = [term];
        continue;
      }
      final exact = <String>{term};
      if (term.length >= 2) {
        final prefix = await store.db.rawQuery(
          'SELECT DISTINCT token FROM tokens WHERE token>=? AND token<? LIMIT 201',
          [term, '$term\uffff'],
        );
        checkCanceled();
        if (prefix.length > 200) truncated = true;
        exact.addAll(prefix.take(200).map((r) => r['token'] as String));
      }
      if (term.length >= 3) {
        final infix = await store.db.rawQuery(
          'SELECT DISTINCT token FROM tokens WHERE token LIKE ? LIMIT 201',
          ['%$term%'],
        );
        checkCanceled();
        if (infix.length > 200) truncated = true;
        exact.addAll(infix.take(200).map((r) => r['token'] as String));
      }
      final distance = term.length >= 8
          ? 2
          : term.length >= 4
          ? 1
          : 0;
      if ((typoTolerance ?? store.settings['typoTolerance'] != false) &&
          distance > 0 &&
          !RegExp(r'^\d+$').hasMatch(term)) {
        final vocabulary = await store.db.rawQuery(
          'SELECT DISTINCT token FROM tokens WHERE length(token) BETWEEN ? AND ? ORDER BY token LIMIT 2001',
          [term.length - distance, term.length + distance],
        );
        checkCanceled();
        if (vocabulary.length > 2000) truncated = true;
        final candidates = vocabulary
            .take(2000)
            .map((r) => r['token'] as String)
            .toList();
        // Comparing every candidate with the term is the one part of a query
        // that is genuinely expensive, so it runs off the UI isolate (L1).
        final matches = await _fuzzyMatches(
          term: term,
          known: exact.toList(),
          candidates: candidates,
          distance: distance,
        );
        checkCanceled();
        for (final token in matches.tokens) {
          exact.add(token);
          fuzzy[token] = term;
        }
        if (matches.truncated) truncated = true;
      }
      expansions[term] = exact.toList();
    }
    final matches = <String, _Match>{};
    for (var t = 0; t < terms.length; t++) {
      checkCanceled();
      final expanded = expansions[terms[t]]!;
      final sqlArgs = <Object?>[...expanded];
      final conditions = [
        'm.deletedUntil IS NULL',
        't.token IN (${List.filled(expanded.length, '?').join(',')})',
      ];
      if (filter.subjectId != null) {
        conditions.add('m.subjectId=?');
        sqlArgs.add(filter.subjectId);
      }
      if (filter.type != null) {
        conditions.add('m.type=?');
        sqlArgs.add(filter.type);
      }
      if (filter.favorites) conditions.add('m.favorite=1');
      if (filter.after != null) {
        conditions.add('m.added>=?');
        sqlArgs.add(filter.after);
      }
      if (filter.before != null) {
        conditions.add('m.added<=?');
        sqlArgs.add(filter.before);
      }
      final rows = await store.db.rawQuery(
        'SELECT t.* FROM tokens t JOIN materials m ON t.materialId=m.id WHERE ${conditions.join(' AND ')} ORDER BY CASE t.field WHEN \'title\' THEN 0 WHEN \'filename\' THEN 1 ELSE 2 END LIMIT 5001',
        sqlArgs,
      );
      checkCanceled();
      if (rows.length > 5000) truncated = true;
      for (final row in rows.take(5000)) {
        final match = matches.putIfAbsent(
          row['materialId'] as String,
          _Match.new,
        );
        match.terms.add(t);
        match.rows.add(row);
      }
    }
    final quoted = RegExp(
      r'"([^"]+)"',
    ).allMatches(query).map((m) => normalize(m.group(1)!)).toList();
    final normalizedQuery = normalize(query.replaceAll('"', ''));
    final hits = <SearchHit>[];
    // Resolve bounded candidates in batches; opening a file is never part of search.
    final ids = matches.keys
        .where((id) => !exactOnly || matches[id]!.terms.length == terms.length)
        .toList();
    if (ids.length > 1000) truncated = true;
    for (var begin = 0; begin < ids.length && begin < 1000; begin += 100) {
      checkCanceled();
      final batch = ids.skip(begin).take(100).toList();
      final materials = await store.db.rawQuery(
        'SELECT m.*,s.name AS subjectName FROM materials m JOIN subjects s ON s.id=m.subjectId WHERE m.deletedUntil IS NULL AND m.id IN (${List.filled(batch.length, '?').join(',')})',
        batch,
      );
      checkCanceled();
      for (final row in materials) {
        checkCanceled();
        final item = MaterialItem(row);
        final match = matches[item.id]!;
        final pageNumbers =
            match.rows
                .map((r) => r['page'] as int)
                .where((p) => p > 0)
                .toSet()
                .toList()
              ..sort();
        if (pageNumbers.length > 900) {
          pageNumbers.removeRange(900, pageNumbers.length);
          truncated = true;
        }
        final pages = await store.matchingPageTexts(item.id, pageNumbers);
        checkCanceled();
        final texts = <String, String>{
          'title': item.title,
          'filename': item.filename,
          'details': item.details,
          'subject': item.subjectName,
          'note': item.body,
          for (final page in pages.entries) 'page:${page.key}': page.value,
        };
        if (quoted.any(
          (phrase) => !texts.values.any((text) {
            if (!exactOnly) return normalize(text).contains(phrase);
            final tokens = words(phrase);
            if (tokens.isEmpty) return false;
            return ' ${words(text).join(' ')} '.contains(
              ' ${tokens.join(' ')} ',
            );
          }),
        )) {
          continue;
        }
        var rank = match.terms.length == terms.length ? 10000 : 0;
        String source = 'content';
        String text = '';
        final normalizedTitle = normalize(item.title);
        if (normalizedTitle == normalizedQuery) {
          rank += 9000;
          source = 'title';
          text = item.title;
        } else if (normalizedTitle.startsWith(normalizedQuery)) {
          rank += 8000;
          source = 'title';
          text = item.title;
        } else if (normalize(item.filename).contains(normalizedQuery)) {
          rank += 7000;
          source = 'filename';
          text = item.filename;
        } else {
          final best = match.rows.toList()
            ..sort(
              (a, b) => _fieldWeight(
                b['field'] as String,
              ).compareTo(_fieldWeight(a['field'] as String)),
            );
          source = best.first['field'] as String;
          text = source == 'content'
              ? (pages[pageNumbers.firstOrNull] ?? '')
              : texts[source] ?? '';
          rank += _fieldWeight(source) * 100;
          if (texts.values.any((s) => normalize(s).contains(normalizedQuery))) {
            rank += 1000;
          }
        }
        final fuzzyTokens = match.rows
            .map((r) => r['token'] as String)
            .where(fuzzy.containsKey)
            .toSet();
        final directTerms = match.rows
            .where((r) => !fuzzy.containsKey(r['token']))
            .map((r) => r['token'] as String)
            .toSet();
        final onlyFuzzy =
            fuzzyTokens.isNotEmpty &&
            terms.any(
              (t) =>
                  !directTerms.any((token) => expansions[t]!.contains(token)),
            );
        if (onlyFuzzy) rank -= 500;
        final matchedWords = match.rows
            .map((r) => r['token'] as String)
            .toSet()
            .toList();
        hits.add(
          SearchHit(
            matchedWords: matchedWords,
            item: item,
            snippet: snippetAround(text, matchedWords),
            source: source,
            pages: source == 'content' ? pageNumbers : const [],
            expanded: onlyFuzzy ? fuzzyTokens.take(3).join(', ') : null,
            allTerms: match.terms.length == terms.length,
            rank: rank,
          ),
        );
      }
    }
    checkCanceled();
    hits.sort((a, b) {
      final rank = b.rank.compareTo(a.rank);
      if (rank != 0) return rank;
      final date = b.item.added.compareTo(a.item.added);
      return date != 0 ? date : a.item.id.compareTo(b.item.id);
    });
    return SearchResults(
      hits.skip(offset).take(limit).toList(),
      limited: truncated,
    );
  }

  int _fieldWeight(String field) => switch (field) {
    'title' => 60,
    'filename' => 50,
    'note' => 40,
    'details' => 35,
    'content' => 30,
    _ => 20,
  };
}

class _Match {
  final Set<int> terms = {};
  final List<Map<String, Object?>> rows = [];
}

/// The tokens one term matched, and whether the scan hit its ceiling.
class _FuzzyMatches {
  final List<String> tokens;
  final bool truncated;
  const _FuzzyMatches(this.tokens, this.truncated);
}

/// Typo matching for one term.
///
/// The candidate list can hold two thousand words, and every one of them is
/// compared with the term: that is the expensive half of a query, so it runs
/// in a worker isolate and leaves the UI thread free to animate (L1).
/// Short lists are scored inline: spawning an isolate would cost more than
/// the comparisons themselves.
Future<_FuzzyMatches> _fuzzyMatches({
  required String term,
  required List<String> known,
  required List<String> candidates,
  required int distance,
}) async {
  if (candidates.length < 256) {
    return _scoreFuzzy(term, known, candidates, distance);
  }
  try {
    return await Isolate.run(
      () => _scoreFuzzy(term, known, candidates, distance),
    );
  } catch (_) {
    // A worker that cannot start must never break the search.
    return _scoreFuzzy(term, known, candidates, distance);
  }
}

/// Pure scoring: no Flutter, no database, safe to run in any isolate.
_FuzzyMatches _scoreFuzzy(
  String term,
  List<String> known,
  List<String> candidates,
  int distance,
) {
  final seen = known.toSet();
  final tokens = <String>[];
  var truncated = false;
  for (final candidate in candidates) {
    if (seen.contains(candidate)) continue;
    if (typoDistance(term, candidate, distance) <= distance) {
      seen.add(candidate);
      tokens.add(candidate);
    }
    if (seen.length >= 240) {
      truncated = true;
      break;
    }
  }
  return _FuzzyMatches(tokens, truncated);
}

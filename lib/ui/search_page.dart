import 'dart:async';
import 'package:flutter/material.dart';
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/indexer.dart';
import '../core/search_engine.dart';
import 'design.dart';
import 'reader_page.dart';

class SearchPage extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  final Subject? subject;
  final String? initialType;
  final bool childRoute;
  final ScrollController? scrollController;
  final bool active;
  const SearchPage({
    super.key,
    required this.store,
    required this.indexer,
    this.subject,
    this.initialType,
    this.childRoute = false,
    this.scrollController,
    this.active = true,
  });
  @override
  State<SearchPage> createState() => SearchPageState();
}

class SearchPageState extends State<SearchPage> with WidgetsBindingObserver {
  final query = TextEditingController(), focus = FocusNode();
  Timer? debounce;
  Future<void> _searchWork = Future<void>.value();
  bool _foreground = true;
  late String? subjectId = widget.subject?.id, type = widget.initialType;
  bool favorites = false, loading = false, exact = false;
  bool refreshNeeded = false, openingReader = false;
  bool clearingRecent = false;
  int days = 0, epoch = 0, limit = 30;
  IndexStatus indexStatus = const IndexStatus();
  SearchResults results = const SearchResults([]);
  String? error;
  List<String> recent = [];
  DateTimeRange? custom;
  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(changed);
    widget.indexer.progressNotifier.addListener(indexingUpdate);
    // Prewarmed (inactive) tabs must not spend launch frames on recents or
    // the pending-count queries; they load the first time the tab is shown.
    if (widget.active) {
      loadRecent();
    } else {
      refreshNeeded = true;
    }
    if (widget.childRoute) {
      WidgetsBinding.instance.addPostFrameCallback((_) => focusSearch());
    }
  }

  @override
  void didUpdateWidget(SearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      focus.unfocus();
      debounce?.cancel();
      epoch++;
      loading = false;
      refreshNeeded = true;
    } else if (!oldWidget.active && widget.active && refreshNeeded) {
      refreshNeeded = false;
      if (query.text.trim().isNotEmpty) run();
      loadRecent();
    }
  }

  @override
  void dispose() {
    epoch++;
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(changed);
    widget.indexer.progressNotifier.removeListener(indexingUpdate);
    query.dispose();
    focus.dispose();
    debounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      debounce?.cancel();
      epoch++;
      loading = false;
      refreshNeeded = true;
    } else if (widget.active && refreshNeeded) {
      refreshNeeded = false;
      if (query.text.trim().isNotEmpty) unawaited(run());
      unawaited(loadRecent());
    }
  }

  void focusSearch() {
    if (mounted && widget.active && ModalRoute.of(context)?.isCurrent == true) {
      focus.requestFocus();
    }
  }

  void changed() {
    if (!widget.active || !_foreground || openingReader) {
      refreshNeeded = true;
      return;
    }
    if (query.text.trim().isNotEmpty) {
      debounce?.cancel();
      // A quarter second: long enough that a word is typed, not spelled one
      // letter at a time, and long enough to keep the scan off the frame
      // budget (L1).
      debounce = Timer(const Duration(milliseconds: 250), run);
    }
  }

  // Indexing ticks are coalesced and only re-run an active query once the
  // indexer settles, so background indexing never restarts search per file.
  void indexingUpdate() {
    if (!mounted) return;
    if (!widget.active || !_foreground || openingReader) {
      refreshNeeded = true;
      return;
    }
    if (query.text.trim().isEmpty) return;
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 400), run);
  }

  /// Puts every item whose text indexing gave up back on the queue (L3/X7).
  Future<void> retryFailed() async {
    final count = await widget.indexer.retryFailed();
    if (!mounted) return;
    feedback(
      context,
      count == 0
          ? 'Nothing to retry.'
          : 'Indexing queued for $count ${count == 1 ? 'material' : 'materials'}.',
    );
  }

  Future<void> loadRecent() async {
    final value = await widget.store.value('queries');
    final status = await widget.store.indexStatus();
    if (mounted) {
      setState(() {
        recent = (value as List? ?? []).cast<String>();
        indexStatus = status;
      });
    }
  }

  void typed(String text) {
    if (exact) {
      exact = false;
    }
    epoch++;
    debounce?.cancel();
    // The same quarter-second settle as the field's own change handler, so
    // typing and pasting take the same path (L1).
    debounce = Timer(const Duration(milliseconds: 250), () {
      limit = 30;
      run();
    });
  }

  Future<void> remember() async {
    final text = query.text.trim();
    if (text.isEmpty) return;
    recent = [text, ...recent.where((q) => q != text)].take(20).toList();
    await widget.store.putValue('queries', recent);
  }

  Future<void> clearRecent() async {
    if (clearingRecent) return;
    setState(() => clearingRecent = true);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    await widget.store.putValue('queries', []);
    if (mounted) {
      setState(() {
        recent = [];
        clearingRecent = false;
      });
    }
  }

  Future<void> run() {
    if (!mounted || !widget.active || !_foreground || openingReader) {
      return Future<void>.value();
    }
    final token = ++epoch;
    // One database search at a time. New requests invalidate running work and
    // queued requests check their token before touching the database.
    return _searchWork = _searchWork.then((_) async {
      if (!mounted ||
          token != epoch ||
          !widget.active ||
          !_foreground ||
          openingReader) {
        return;
      }
      await _runSearch(token);
    });
  }

  Future<void> _runSearch(int token) async {
    if (query.text.trim().isEmpty) {
      setState(() {
        results = const SearchResults([]);
        loading = false;
        error = null;
      });
      return;
    }
    setState(() => loading = true);
    try {
      final found = await SearchEngine(widget.store).search(
        query.text,
        limit: limit,
        typoTolerance: exact ? false : null,
        isCanceled: () =>
            !mounted ||
            token != epoch ||
            !widget.active ||
            !_foreground ||
            openingReader,
        filter: SearchFilter(
          subjectId: subjectId,
          type: type,
          favorites: favorites,
          after:
              custom?.start.millisecondsSinceEpoch ??
              (days == 0
                  ? null
                  : DateTime.now()
                        .subtract(Duration(days: days))
                        .millisecondsSinceEpoch),
          before: custom?.end
              .add(const Duration(days: 1, milliseconds: -1))
              .millisecondsSinceEpoch,
        ),
      );
      if (!mounted ||
          token != epoch ||
          !widget.active ||
          !_foreground ||
          openingReader) {
        return;
      }
      final status = await widget.store.indexStatus();
      if (mounted && token == epoch) {
        setState(() {
          results = found;
          indexStatus = status;
          loading = false;
          error = null;
        });
      }
    } on SearchCanceled {
      // A newer query or lifecycle transition owns the next visible state.
    } catch (e) {
      if (mounted && token == epoch) {
        setState(() {
          error = readableError(e);
          loading = false;
        });
      }
    }
  }

  Future<void> open(MaterialItem item, {int? page}) async {
    if (!mounted || openingReader) return;
    openingReader = true;
    epoch++;
    debounce?.cancel();
    loading = false;
    refreshNeeded = true;
    final hit = results.hits.where((h) => h.item.id == item.id).firstOrNull;
    final readerQuery =
        hit != null &&
            !normalize(hit.snippet).contains(normalize(query.text)) &&
            hit.matchedWords.isNotEmpty
        ? hit.matchedWords.first
        : query.text;
    focus.unfocus();
    try {
      await remember();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReaderPage(
            store: widget.store,
            indexer: widget.indexer,
            item: item,
            matchPage: page,
            matchQuery: readerQuery,
          ),
        ),
      );
    } finally {
      openingReader = false;
      if (mounted && widget.active && _foreground && refreshNeeded) {
        refreshNeeded = false;
        unawaited(run());
      }
    }
  }

  void filterChanged() {
    limit = 30;
    run();
  }

  Future<void> filters() async {
    await sheet(
      context,
      StatefulBuilder(
        builder: (context, set) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            sheetHeader(context, 'Filter results'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: FutureBuilder<List<Subject>>(
                future: widget.store.subjects(),
                builder: (context, snapshot) => DropdownButtonFormField<String>(
                  initialValue:
                      snapshot.data?.any((s) => s.id == subjectId) == true
                      ? subjectId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'In subjects'),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('All subjects'),
                    ),
                    for (final s in snapshot.data ?? [])
                      DropdownMenuItem(
                        value: s.id,
                        child: Text(
                          s.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => set(() => subjectId = v),
                ),
              ),
            ),
            PressScale(
              child: SwitchListTile(
                title: const Text('Favorites only'),
                value: favorites,
                onChanged: (value) => set(() => favorites = value),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Date added',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final value in [0, 7, 30])
                        PressScale(
                          child: ChoiceChip(
                            label: Text(
                              value == 0 ? 'Any time' : 'Last $value days',
                            ),
                            selected: days == value && custom == null,
                            onSelected: (_) => set(() {
                              days = value;
                              custom = null;
                            }),
                          ),
                        ),
                      PressScale(
                        child: ActionChip(
                          label: Text(
                            custom == null ? 'Choose dates' : 'Custom dates',
                          ),
                          onPressed: () async {
                            final chosen = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now(),
                              initialDateRange: custom,
                            );
                            if (chosen != null) set(() => custom = chosen);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: PressScale(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Show results'),
                      ),
                    ),
                  ),
                  PressScale(
                    child: TextButton(
                      onPressed: () {
                        set(() {
                          favorites = false;
                          days = 0;
                          custom = null;
                          type = null;
                          subjectId = null;
                        });
                      },
                      child: const Text('Clear filters'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted) {
      setState(() {});
      filterChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
        child: TextField(
          controller: query,
          focusNode: focus,
          onChanged: typed,
          onSubmitted: (_) {
            remember();
            run();
          },
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search your library',
            // shrink-wrapped: the 48 slot must not stretch the 20px glyph, and
            // an unwrapped Center would grow to the field's full width and
            // squeeze the input down to zero.
            prefixIcon: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: const AppIcon(AppIcons.search, size: 20),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 48,
              minHeight: 48,
            ),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: query,
              builder: (context, value, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(scale: animation, child: child),
                ),
                child: value.text.isNotEmpty
                    ? SketchButton(
                        key: const ValueKey('search-clear-btn'),
                        Sketch.close,
                        label: 'Clear search',
                        onPressed: () {
                          query.clear();
                          typed('');
                          setState(() {});
                        },
                      )
                    : const SizedBox.shrink(
                        key: ValueKey('search-clear-empty'),
                      ),
              ),
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 48,
              minHeight: 48,
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                subjectId == null
                    ? 'All subjects'
                    : 'In ${widget.subject?.name ?? 'this subject'}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            if (subjectId != null)
              PressScale(
                child: TextButton(
                  onPressed: () {
                    setState(() => subjectId = null);
                    filterChanged();
                  },
                  child: const Text('Search all'),
                ),
              ),
            SketchButton(
              Sketch.settings,
              label: 'Search filters',
              onPressed: filters,
            ),
          ],
        ),
      ),
      TypeFilters(
        value: type,
        onChanged: (v) {
          setState(() => type = v);
          filterChanged();
        },
      ),
      if (favorites || days != 0 || custom != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Text(
            '${favorites ? 'Favorites only · ' : ''}${custom != null
                ? 'Custom dates'
                : days == 0
                ? 'Any time'
                : 'Last $days days'}',
          ),
        ),
      if (results.hits.any((h) => h.expanded != null))
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Also matching ${results.hits.firstWhere((h) => h.expanded != null).expanded}',
              ),
              PressScale(
                child: TextButton(
                  onPressed: () {
                    setState(() => exact = true);
                    run();
                  },
                  child: const Text('Use exact query'),
                ),
              ),
            ],
          ),
        ),
      if (loading)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 22, vertical: 8),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      if (error != null)
        EmptyState.failed(
          title: 'Search could not finish.',
          body: error!,
          action: PressScale(
            child: OutlinedButton(
              onPressed: run,
              child: const Text('Try again'),
            ),
          ),
        )
      else if (query.text.trim().isEmpty) ...[
        if (recent.isNotEmpty)
          AnimatedSize(
            duration: Motion.time(context, const Duration(milliseconds: 180)),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: clearingRecent
                ? const SizedBox(width: double.infinity)
                : Column(
                    children: [
                      SectionLabel(
                        'Recent searches',
                        action: PressScale(
                          child: TextButton(
                            onPressed: clearRecent,
                            child: const Text('Clear'),
                          ),
                        ),
                      ),
                      for (final text in recent.take(5))
                        PressScale(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 22,
                            ),
                            leading: const SketchIcon(Sketch.search, size: 20),
                            title: Text(text),
                            onTap: () {
                              query.text = text;
                              setState(() {});
                              run();
                            },
                          ),
                        ),
                    ],
                  ),
          )
        else
          const EmptyState.notYet(
            title: 'Search your library.',
            body: 'Find a title, a note, or words inside a PDF.',
            icon: Sketch.search,
          ),
      ] else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
          child: Text(
            '${results.hits.length}${results.hits.length == limit ? '+' : ''} ${results.hits.length == 1 ? 'material' : 'materials'} found',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        if (results.limited)
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 0, 22, 14),
            child: Text('Some broad matches were limited. Add another word.'),
          ),
        if (indexStatus.busy)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
            child: Text(
              '${indexStatus.waiting} ${indexStatus.waiting == 1 ? 'material needs' : 'materials need'} text indexing. Their titles are searchable now.',
            ),
          ),
        if (indexStatus.hasFailures)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${indexStatus.failed} ${indexStatus.failed == 1 ? 'material could' : 'materials could'} not be indexed. Their text will not appear in search.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                PressScale(
                  child: TextButton(
                    onPressed: retryFailed,
                    child: const Text('Retry'),
                  ),
                ),
              ],
            ),
          ),
        if (!loading && results.hits.isEmpty)
          EmptyState.noMatch(
            query: query.text.trim(),
            title: 'Nothing found for “${query.text.trim()}”.',
            body: indexStatus.hasFailures
                ? 'Some content could not be indexed. Retry it, then search again.'
                : indexStatus.busy
                ? 'Some content is not indexed yet. Try a title or retry indexing from material details.'
                : subjectId != null
                ? 'Try another word or search all subjects.'
                : favorites || type != null || days > 0 || custom != null
                ? 'Try clearing filters or another word.'
                : 'Try a shorter word, a different phrase, or a title.',
            resetLabel: favorites || type != null || days > 0 || custom != null
                ? 'Clear filters and edit search'
                : 'Edit search',
            onReset: () {
              setState(() {
                type = null;
                subjectId = null;
                favorites = false;
                days = 0;
                custom = null;
              });
              focusSearch();
              run();
            },
          ),
        if (results.hits.isNotEmpty)
          FadeIn(
            duration: Motion.instant,
            child: Column(
              children: [
                for (var i = 0; i < results.hits.length; i++)
                  SearchResultCard(
                    store: widget.store,
                    query: query.text,
                    key: ValueKey(results.hits[i].item.id),
                    item: results.hits[i].item,
                    hit: results.hits[i],
                    onOpen: () => open(
                      results.hits[i].item,
                      page: results.hits[i].pages.firstOrNull,
                    ),
                    onPage: (page) => open(results.hits[i].item, page: page),
                    onFavorite: () => toggleFavoriteWithUndo(
                      context,
                      widget.store,
                      results.hits[i].item,
                    ),
                    onMore: () => materialActions(
                      context,
                      widget.store,
                      widget.indexer,
                      results.hits[i].item,
                    ),
                  ),
              ],
            ),
          ),
        if (results.hits.length == limit)
          PressScale(
            child: TextButton(
              onPressed: () {
                limit += 30;
                run();
              },
              child: const Text('Show more results'),
            ),
          ),
      ],
      SizedBox(
        height: listBottomPadding(
          context,
          chrome: widget.childRoute ? 24 : 100,
        ),
      ),
    ];
    final body = ListView.builder(
      controller: widget.scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      key: const PageStorageKey('search'),
      itemCount: children.length,
      itemBuilder: (context, i) => children[i],
    );
    return widget.childRoute
        ? Scaffold(
            appBar: AppBar(
              leading: SketchButton(
                Sketch.back,
                label: 'Back',
                onPressed: () => Navigator.pop(context),
              ),
              title: const Text('Search'),
            ),
            body: body,
          )
        : body;
  }
}

class TypeFilters extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  const TypeFilters({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    const items = <(String?, String)>[
      (null, 'All'),
      ('pdf', 'PDFs'),
      ('note', 'Notes'),
      ('image', 'Images'),
    ];
    final selectedIndex = items.indexWhere((e) => e.$1 == value).clamp(0, 3);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = constraints.maxWidth / items.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: Motion.time(
                  context,
                  const Duration(milliseconds: 240),
                ),
                curve: Curves.easeOutCubic,
                left: selectedIndex * itemWidth,
                bottom: 0,
                width: itemWidth,
                height: 2.5,
                child: Center(
                  child: Container(
                    width: itemWidth * 0.65,
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: scheme.onSurface,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final entry in items)
                    Expanded(
                      child: Semantics(
                        selected: value == entry.$1,
                        button: true,
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              onChanged(entry.$1);
                            },
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 2,
                              ),
                              child: AnimatedDefaultTextStyle(
                                duration: Motion.time(
                                  context,
                                  const Duration(milliseconds: 200),
                                ),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: value == entry.$1
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: value == entry.$1
                                      ? scheme.onSurface
                                      : scheme.onSurfaceVariant,
                                  fontFamily:
                                      theme.textTheme.bodyMedium?.fontFamily,
                                ),
                                child: Text(
                                  entry.$2,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One action in a result header. Icon-only, so it carries its own label
/// for anyone who cannot see the glyph.
class _ResultAction extends StatelessWidget {
  final Sketch icon;
  final String label;
  final VoidCallback onPressed;
  final bool filled;
  const _ResultAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      child: IconButton(
        onPressed: onPressed,
        tooltip: label,
        icon: SketchIcon(
          icon,
          size: 20,
          filled: filled,
          color: filled ? scheme.secondary : scheme.onSurfaceVariant,
        ),
        splashRadius: 24,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class SearchResultCard extends StatefulWidget {
  final LibraryStore store;
  final String query;
  final MaterialItem item;
  final SearchHit? hit;
  final VoidCallback onOpen, onFavorite, onMore;
  final ValueChanged<int>? onPage;
  const SearchResultCard({
    super.key,
    required this.store,
    required this.query,
    required this.item,
    this.hit,
    required this.onOpen,
    required this.onFavorite,
    required this.onMore,
    this.onPage,
  });
  @override
  State<SearchResultCard> createState() => _SearchResultCardState();
}

class _SearchResultCardState extends State<SearchResultCard> {
  bool expanded = false;
  Future<List<Map<String, Object?>>>? stored;

  /// The star flips the moment it is tapped. The refreshed search results
  /// arrive a beat later and would otherwise make it look unresponsive.
  bool? starred;

  bool get isFavorite => starred ?? widget.item.favorite;

  @override
  void initState() {
    super.initState();
    resolvePages();
  }

  @override
  void didUpdateWidget(SearchResultCard old) {
    super.didUpdateWidget(old);
    if (old.item.id != widget.item.id ||
        old.hit?.pages.length != widget.hit?.pages.length) {
      resolvePages();
    }
    if (old.item.id != widget.item.id ||
        old.item.favorite != widget.item.favorite) {
      starred = null;
    }
  }

  /// Page text is only read when the hit really has matching pages; a
  /// title-only hit paints its stored snippet and never touches the database.
  /// Resolved once per hit so rebuilds (filters, expansion, indexing) cannot
  /// re-query the same pages.
  void resolvePages() {
    final hit = widget.hit;
    stored = hit == null || hit.pages.isEmpty
        ? null
        : widget.store.pageTexts(widget.item.id);
  }

  void go(int? page) {
    if (page == null || page == 0) {
      widget.onOpen();
    } else {
      widget.onPage?.call(page);
    }
  }

  Widget snippet(String text) {
    final terms = [
      ...words(widget.query),
      if (widget.hit?.expanded != null) widget.hit!.expanded!,
    ];
    final pattern = terms.isEmpty
        ? null
        : RegExp(terms.map(RegExp.escape).join('|'), caseSensitive: false);
    final spans = <InlineSpan>[];
    final ranges = <TextSelection>[];
    var offset = 0;
    for (final match in pattern?.allMatches(text) ?? <RegExpMatch>[]) {
      ranges.add(
        TextSelection(baseOffset: match.start, extentOffset: match.end),
      );
      if (match.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: const TextStyle(color: ink),
        ),
      );
      offset = match.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    return HighlightSweep(
      matches: ranges,
      text: TextSpan(
        children: spans,
        style: TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 15,
          height: 1.6,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }

  String get typeLabel => widget.item.type == 'pdf'
      ? 'PDF'
      : widget.item.type == 'image'
      ? 'Image'
      : 'Note';

  Widget rows(BuildContext context, List<Map<String, Object?>>? data) {
    final hit = widget.hit!;
    final pages = hit.pages.isEmpty
        ? const <int>[0]
        : hit.pages.take(expanded ? 900 : 2).toList();
    return Column(
      children: [
        for (final page in pages)
          Builder(
            builder: (_) => PressScale(
              child: InkWell(
                onTap: () => go(page),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          page == 0 ? typeLabel : 'p. $page',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: snippet(
                          page == 0
                              ? hit.snippet
                              : snippetAround(
                                  data
                                              ?.where((r) => r['page'] == page)
                                              .firstOrNull?['text']
                                          as String? ??
                                      hit.snippet,
                                  [
                                    ...words(widget.query),
                                    if (hit.expanded != null) hit.expanded!,
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const SketchIcon(Sketch.arrow, size: 20),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const Divider(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hit = widget.hit!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: PressScale(
                  child: InkWell(
                    onTap: () => go(null),
                    onLongPress: widget.onMore,
                    child: Row(
                      children: [
                        SketchIcon(
                          widget.item.type == 'pdf'
                              ? Sketch.pdf
                              : widget.item.type == 'image'
                              ? Sketch.image
                              : Sketch.note,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.item.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${widget.item.subjectName} · ${hit.pages.isEmpty ? typeLabel : countLabel(hit.pages.length, 'matching page')}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // The result header carries its own actions: search is where
              // people organise, so starring must not need a long-press
              // nobody knows about (U2).
              _ResultAction(
                icon: Sketch.heart,
                label: isFavorite
                    ? 'Remove from favorites'
                    : 'Add to favorites',
                filled: isFavorite,
                onPressed: () {
                  setState(() => starred = !isFavorite);
                  widget.onFavorite();
                },
              ),
              _ResultAction(
                icon: Sketch.more,
                label: 'More actions',
                onPressed: widget.onMore,
              ),
            ],
          ),
          if (stored == null)
            rows(context, null)
          else
            FutureBuilder<List<Map<String, Object?>>>(
              future: stored,
              builder: (context, snapshot) => rows(context, snapshot.data),
            ),
          if (hit.pages.length > 2)
            PressScale(
              child: TextButton(
                onPressed: () => setState(() => expanded = !expanded),
                child: Text(
                  expanded
                      ? 'Hide extra matches'
                      : 'View ${countLabel(hit.pages.length - 2, 'more matching page')}',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

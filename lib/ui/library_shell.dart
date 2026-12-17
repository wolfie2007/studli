import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderSliverMultiBoxAdaptor, SliverMultiBoxAdaptorParentData;
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/note_drafts.dart';
import '../core/indexer.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'continue_card.dart';
import 'onboarding.dart';
import 'tea_cup.dart';
import 'book_shelf.dart';
import 'search_page.dart';
import 'settings_page.dart';
import 'subject_forms.dart';
import '../features/classroom_sync/classroom_sync_page.dart';
import '../features/classroom_sync/sync_repository.dart';
import 'subject_book.dart';
import 'material_row.dart';
import 'reader_page.dart';
import 'note_editor.dart';
import 'import_page.dart';
import 'backup_pages.dart';
import 'opening.dart';
import '../features/timetable/timetable_pages.dart';
import '../features/timetable/timetable_reminders.dart';
import '../services/deep_link_router.dart';
import '../services/widget_sync.dart';
import '../services/app_destination.dart';
import '../features/tools/tools_page.dart';

const _shelfMaxWidth = 840.0;

class LibraryShell extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  const LibraryShell({super.key, required this.store, required this.indexer});
  @override
  State<LibraryShell> createState() => _LibraryShellState();
}

class _LibraryShellState extends State<LibraryShell>
    with TickerProviderStateMixin, RestorationMixin, WidgetsBindingObserver {
  late final pager = AnimationController.unbounded(
    vsync: this,
    value: tab.toDouble(),
  );
  final pagerLocked = ValueNotifier(false);
  bool navDragging = false;
  bool pageDragging = false;
  int? jumpFrom;
  final libraryNavigator = GlobalKey<NavigatorState>();
  final libraryHeroes = HeroController();
  late final _LibraryStackObserver libraryStack = _LibraryStackObserver((
    hasSubject,
    dockVisible,
  ) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final subjectId = libraryStack.subjectId;
      final chrome = libraryChrome[libraryStack.currentPage];
      final nextActions = chrome != null && chrome.selectionActive
          ? chrome.actions
          : null;
      if (!mounted ||
          (libraryHasSubject == hasSubject &&
              libraryDockVisible == dockVisible &&
              libraryActions == nextActions &&
              savedSubjectId.value == subjectId)) {
        return;
      }
      setState(() {
        libraryHasSubject = hasSubject;
        libraryDockVisible = dockVisible;
        libraryScroll = chrome?.controller;
        librarySelectionActive = chrome?.selectionActive ?? false;
        libraryActions = nextActions;
        if (savedSubjectId.value != subjectId) {
          savedSubjectId.value = subjectId;
          savedSubjectScroll.value = 0;
        }
      });
      updatePagerLock();
    });
  });
  bool libraryHasSubject = false;
  bool libraryDockVisible = true;
  bool librarySelectionActive = false;
  ScrollController? libraryScroll;
  StudliSelectionActions? libraryActions;

  /// What the text indexer still owes the library. The badge and the search
  /// line read the same numbers, so they cannot disagree (L3/X7).
  IndexStatus indexStatus = const IndexStatus();
  bool _indexStatusLoading = false;
  bool _indexStatusStale = false;

  Future<void> refreshIndexStatus() async {
    if (_indexStatusLoading) {
      _indexStatusStale = true;
      return;
    }
    _indexStatusLoading = true;
    try {
      do {
        _indexStatusStale = false;
        final status = await widget.store.indexStatus();
        if (!mounted) return;
        if (status.waiting != indexStatus.waiting ||
            status.failed != indexStatus.failed) {
          setState(() => indexStatus = status);
        }
      } while (_indexStatusStale);
    } finally {
      _indexStatusLoading = false;
    }
  }

  final libraryChrome = <Route<dynamic>, _LibraryChrome>{};
  final savedSubjectId = RestorableStringN(null);
  final savedSubjectScroll = RestorableDouble(0);
  void registerLibraryChrome(
    Route<dynamic> route,
    ScrollController? controller,
    bool selectionActive,
    StudliSelectionActions? actions,
  ) {
    if (!mounted) return;
    if (controller == null) {
      libraryChrome.remove(route);
    } else {
      if (libraryChrome[route]?.controller != controller) {
        controller.addListener(() {
          if (mounted &&
              route.settings.name == '/subject/${savedSubjectId.value}' &&
              controller.positions.length == 1) {
            savedSubjectScroll.value = controller.offset.clamp(
              0,
              double.infinity,
            );
          }
        });
      }
      libraryChrome[route] = _LibraryChrome(
        controller,
        selectionActive,
        actions,
      );
    }
    final chrome = libraryChrome[libraryStack.currentPage];
    final nextActions = chrome != null && chrome.selectionActive
        ? chrome.actions
        : null;
    if (libraryScroll != chrome?.controller ||
        librarySelectionActive != (chrome?.selectionActive ?? false) ||
        libraryActions != nextActions) {
      setState(() {
        libraryScroll = chrome?.controller;
        librarySelectionActive = chrome?.selectionActive ?? false;
        libraryActions = nextActions;
      });
    }
  }

  void updatePagerLock() {
    pagerLocked.value = navDragging || (tab == 0 && libraryHasSubject);
  }

  int pagerEpoch = 0;
  final savedScroll = List.generate(4, (_) => RestorableDouble(0));
  late final tabScrollControllers = List.generate(4, (i) {
    final controller = ScrollController(
      initialScrollOffset: savedScroll[i].value,
    );
    controller.addListener(() {
      if (controller.positions.length == 1) {
        savedScroll[i].value = controller.offset.clamp(0, double.infinity);
      }
    });
    return controller;
  });
  @override
  String get restorationId => 'library_navigation';
  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(savedSubjectId, 'open_subject');
    registerForRestoration(savedSubjectScroll, 'subject_scroll');
    for (var i = 0; i < savedScroll.length; i++) {
      registerForRestoration(
        savedScroll[i],
        AppDestination.values[i].scrollRestorationKey,
      );
    }
    if (!initialRestore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (var i = 0; i < tabScrollControllers.length; i++) {
          final controller = tabScrollControllers[i];
          if (controller.positions.length == 1) {
            controller.jumpTo(
              savedScroll[i].value.clamp(
                controller.position.minScrollExtent,
                controller.position.maxScrollExtent,
              ),
            );
          }
        }
      });
    }
  }

  ScrollController get homeScrollController => tabScrollControllers[0];
  late int tab = AppDestination.fromSettings(widget.store.settings).index;
  bool importing = false;
  bool reminding = false;
  int shareRoutes = 0;
  Future<void>? shareWork;
  // The opening host owns startup; shell is always ready to receive routes.
  final bool opening = false;
  List<IncomingFile> pending = [];
  @override
  void initState() {
    super.initState();
    // Persist the interpreted legacy destination once, before any future
    // selection. New selections never reinterpret the old numeric lastTab.
    if (widget.store.settings['lastDestination'] !=
        AppDestination.values[tab].name) {
      unawaited(
        widget.store.setSetting(
          'lastDestination',
          AppDestination.values[tab].name,
          notify: false,
        ),
      );
    }
    WidgetsBinding.instance.addObserver(this);
    WidgetSync.bind(widget.store);
    widget.store.addListener(changed);
    widget.store.addListener(_onDataChanged);
    widget.store.subjectsNotifier.addListener(_onDataChanged);
    widget.store.timetableNotifier.addListener(_onDataChanged);
    widget.store.timetableNotifier.addListener(syncReminders);
    widget.indexer.progressNotifier.addListener(refreshIndexStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncReminders();
      unawaited(refreshIndexStatus());
    });
    PlatformBridge.channel.setMethodCallHandler((call) async {
      if (call.method == 'shareReady') await shares();
      if (call.method == 'backupReminder') await openReminder();
      if (call.method == 'platformNotice') await platformNotice();
      if (call.method == 'deepLink' && call.arguments is String) {
        await _processDeepLink(call.arguments as String);
      }
    });
    shares();
    platformNotice();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      widget.indexer.releaseStartup();
      WidgetSync.request(delay: const Duration(seconds: 3));
      final initialLink = await PlatformBridge.consumeInitialDeepLink();
      if (initialLink != null && mounted) {
        await _processDeepLink(initialLink);
      }
      await shares();
      if (mounted &&
          pending.isEmpty &&
          !importing &&
          !reminding &&
          shareRoutes == 0) {
        await resume();
      }
    });
  }

  Future<void> platformNotice() async {
    try {
      final notice = await PlatformBridge.consumeNotice();
      if (notice?['backup'] == true) {
        await widget.store.setSetting('lastBackupAt', notice!['date']);
        await widget.store.setSetting('lastBackupLocation', notice['location']);
      }
      final message = notice?['message'] as String?;
      if (message != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) feedback(context, message);
        });
      }
    } catch (_) {
      /* Host tests do not have an Android bridge. */
    }
  }

  Future<void> resume() async {
    if (!mounted || opening || !widget.store.onboarded) return;
    if (await openReminder()) return;
    final id = widget.store.settings['resumeItem'] as String?;
    if (id != null) {
      final item = await widget.store.item(id);
      if (mounted && item != null && pending.isEmpty) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ReaderPage(
              store: widget.store,
              indexer: widget.indexer,
              item: item,
            ),
          ),
        );
      }
    }
  }

  Future<bool> openReminder() async {
    if (!mounted ||
        opening ||
        !widget.store.onboarded ||
        importing ||
        reminding) {
      return false;
    }
    reminding = true;
    try {
      if (!await PlatformBridge.consumeBackupReminder() ||
          !mounted ||
          opening ||
          !widget.store.onboarded) {
        return false;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CreateBackupPage(store: widget.store),
        ),
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      reminding = false;
    }
  }

  @override
  void dispose() {
    WidgetSync.unbind(widget.store);
    pager.dispose();
    pagerLocked.dispose();
    for (final controller in tabScrollControllers) {
      controller.dispose();
    }
    for (final offset in savedScroll) {
      offset.dispose();
    }
    savedSubjectId.dispose();
    savedSubjectScroll.dispose();
    widget.store.removeListener(changed);
    widget.store.removeListener(_onDataChanged);
    widget.store.subjectsNotifier.removeListener(_onDataChanged);
    widget.store.timetableNotifier.removeListener(_onDataChanged);
    widget.store.timetableNotifier.removeListener(syncReminders);
    widget.indexer.progressNotifier.removeListener(refreshIndexStatus);
    PlatformBridge.channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      WidgetSync.flush();
    } else if (state == AppLifecycleState.resumed) {
      unawaited(
        widget.store.refreshSettings().then((_) {
          if (mounted) syncReminders();
        }),
      );
    }
  }

  void _onDataChanged() {
    WidgetSync.request();
    unawaited(refreshIndexStatus());
  }

  Future<void> _processDeepLink(String url) async {
    await DeepLinkRouter.handle(
      context,
      uriString: url,
      store: widget.store,
      indexer: widget.indexer,
      onSelectTab: goToTab,
      onOpenSubject: openSubject,
      onPrepareNavigation: prepareExternalNavigation,
      onOpenSearch: openSearch,
    );
  }

  /// Nested Library routes have the same guards as routes above the shell.
  /// A consumed Back (draft save, confirmation, selection) consumes the link.
  Future<bool> prepareExternalNavigation() async {
    if (importing || adding || reminding) return false;
    final navigator = libraryNavigator.currentState;
    if (navigator == null) return true;
    while (libraryStack.routes.length > 1) {
      final top = libraryStack.routes.last;
      if (top.settings.name?.startsWith('/subject/') == true &&
          !librarySelectionActive) {
        return true;
      }
      await navigator.maybePop();
      if (!mounted || top.isActive) return false;
    }
    return true;
  }

  void openSearch() {
    goToTab(0);
    libraryNavigator.currentState?.popUntil((route) => route.isFirst);
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => SearchPage(
            store: widget.store,
            indexer: widget.indexer,
            childRoute: true,
          ),
        ),
      ),
    );
  }

  void openSubject(String subjectId) {
    tapTab(0);
    libraryNavigator.currentState?.pushNamed('/subject/$subjectId');
  }

  void changed() {
    if (!mounted) return;
    setState(() {});
    if (widget.store.onboarded && pending.isNotEmpty && !importing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) shares();
      });
    }
  }

  void syncReminders() {
    if (!mounted) return;
    unawaited(syncTimetableReminders(widget.store));
  }

  Future<void> shares() =>
      shareWork ??= drainShares().whenComplete(() => shareWork = null);

  Future<void> drainShares() async {
    try {
      while (mounted) {
        final incoming = await PlatformBridge.pendingShares();
        if (!mounted) return;
        pending = incoming;
        setState(() {});
        if (opening ||
            !widget.store.onboarded ||
            pending.isEmpty ||
            importing) {
          return;
        }
        await showPending();
      }
    } catch (_) {
      /* Native bridge is absent in host tests. */
    }
  }

  Future<void> showPending() async {
    if (opening || importing || pending.isEmpty || !mounted) return;
    importing = true;
    shareRoutes++;
    final current = List<IncomingFile>.from(pending);
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImportPage(
            store: widget.store,
            files: current,
            onSaved: widget.indexer.kick,
            indexer: widget.indexer,
          ),
        ),
      );
      await PlatformBridge.clearShares(current.map((f) => f.path).toList());
      pending = [];
    } finally {
      importing = false;
    }
  }

  bool adding = false;
  Future<void> add({String? subjectId}) async {
    if (adding) return;
    adding = true;
    try {
      await addMaterial(
        context,
        widget.store,
        widget.indexer,
        subjectId: subjectId,
        // The import can land in the subject it was started from, or one
        // chosen inside the review page; either way the finished button
        // opens that subject instead of dropping back to the shelf.
        onOpenSubject: openSubject,
      );
    } finally {
      adding = false;
    }
  }

  /// The tab is now [value].
  ///
  /// This is the plain state change: a swipe settled here, a drag ended here,
  /// or a link opened this tab. It never means "the person tapped the tab they
  /// are already on" - that is [tapTab].
  void showTab(int value) {
    if (!mounted || value < 0 || value > 3) return;
    if (tab == value) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => tab = value);
    updatePagerLock();
    widget.store.setSetting(
      'lastDestination',
      AppDestination.values[value].name,
      notify: false,
    );
  }

  /// Switches to [value] and moves the pager with it.
  ///
  /// This is what a link or a programmatic jump uses: the tab changes, and
  /// nothing is treated as a reselect.
  void goToTab(int value) {
    if (!mounted || value < 0 || value > 3) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      navDragging = false;
      pagerEpoch++;
    });
    updatePagerLock();
    // Deliberate jumps move two pages at most: the page we leave and the page
    // we land on. Interrupting a settle mid-flight keeps the plain spring.
    jumpFrom = tab;
    showTab(value);
    if (Motion.reduced(context)) {
      pager.value = value.toDouble();
    } else {
      pager.animateWith(
        Motion.simulation(pager.value, value.toDouble(), pager.velocity),
      );
    }
  }

  /// A person tapped a tab.
  ///
  /// One rule for every tab (C2): tapping the tab you are already on goes up
  /// - the Library pops back to the shelf, every other tab scrolls back to the
  /// top. Tapping a different tab switches to it.
  void tapTab(int value) {
    if (!mounted || value < 0 || value > 3) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (value == tab &&
        !pager.isAnimating &&
        !navDragging &&
        !pageDragging &&
        (pager.value - value).abs() < Motion.tolerance.distance) {
      goUp(value);
      return;
    }
    goToTab(value);
  }

  /// Goes up one level in the current tab.
  ///
  /// The Library has a stack - a subject is pushed onto the shelf - so it pops
  /// back to the shelf. Every other tab is one page, so it scrolls back to the
  /// top.
  void goUp(int value) {
    if (value == 0 && libraryHasSubject) {
      libraryNavigator.currentState?.popUntil((route) => route.isFirst);
      return;
    }
    final controller = tabScrollControllers[value];
    if (controller.positions.length == 1) {
      if (Motion.reduced(context)) {
        controller.jumpTo(controller.position.minScrollExtent);
        return;
      }
      controller.animateTo(
        controller.position.minScrollExtent,
        duration: Motion.time(context, Motion.spatial),
        curve: Motion.easeOut,
      );
    }
  }

  void beginNavDrag() {
    FocusManager.instance.primaryFocus?.unfocus();
    jumpFrom = null;
    pager.stop();
    pagerLocked.value = true;
    setState(() {
      navDragging = true;
      pagerEpoch++;
    });
  }

  void updateNavDrag(double value) {
    if (navDragging) pager.value = value;
  }

  void endNavDrag(int target, double velocity) {
    if (!mounted) return;
    setState(() => navDragging = false);
    updatePagerLock();
    showTab(target);
    if (Motion.reduced(context)) {
      pager.value = target.toDouble();
    } else {
      pager.animateWith(
        Motion.simulation(pager.value, target.toDouble(), velocity),
      );
    }
  }

  Route<void> libraryRoute(RouteSettings settings) => MaterialPageRoute<void>(
    settings: settings,
    builder: (_) => settings.name?.startsWith('/subject/') == true
        ? _RestoredSubject(
            id: settings.name!.substring('/subject/'.length),
            store: widget.store,
            indexer: widget.indexer,
            initialScroll: savedSubjectScroll.value,
            onAdd: add,
            onNavigate: tapTab,
          )
        : LibraryHome(
            store: widget.store,
            indexer: widget.indexer,
            onAdd: add,
            onNavigate: tapTab,
            scrollController: homeScrollController,
          ),
  );

  @override
  Widget build(BuildContext context) {
    // The floating chrome steps aside only while the keyboard actually
    // occupies the bottom of the window (V6). Focus alone is not a keyboard:
    // a hardware keyboard, or Back dismissing the IME while a field keeps
    // focus, must bring the bar straight back. The room for it stays reserved
    // in listBottomPadding, so content does not jump either way.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (!widget.store.onboarded) {
      return OnboardingPage(
        store: widget.store,
        sharedCount: pending.length,
        indexer: widget.indexer,
        onRestore: () => chooseRestore(context, widget.store),
      );
    }
    return PopScope(
      canPop: tab != 0 || !libraryHasSubject,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && tab == 0) libraryNavigator.currentState?.maybePop();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _shelfMaxWidth),
              child: Stack(
                children: [
                  PagerLock(
                    locked: pagerLocked,
                    child: MotionPager(
                      onDragging: (value) {
                        pageDragging = value;
                      },
                      externalDriving: navDragging,
                      interactionEpoch: pagerEpoch,
                      jumpFrom: jumpFrom,
                      progress: pager,
                      selected: tab,
                      onSettled: showTab,
                      children: [
                        _LibraryChromeScope(
                          register: registerLibraryChrome,
                          child: HeroControllerScope(
                            controller: libraryHeroes,
                            child: Navigator(
                              key: libraryNavigator,
                              observers: [libraryStack],
                              onGenerateRoute: libraryRoute,
                              onGenerateInitialRoutes: (_, _) => [
                                libraryRoute(const RouteSettings(name: '/')),
                                if (savedSubjectId.value != null)
                                  libraryRoute(
                                    RouteSettings(
                                      name: '/subject/${savedSubjectId.value}',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        MaterialsList(
                          store: widget.store,
                          indexer: widget.indexer,
                          favorites: true,
                          scrollController: tabScrollControllers[1],
                          onAdd: add,
                          onNavigate: tapTab,
                        ),
                        ToolsPage(
                          store: widget.store,
                          scrollController: tabScrollControllers[2],
                        ),
                        SettingsPage(
                          active: tab == 3,
                          scrollController: tabScrollControllers[3],
                          store: widget.store,
                          indexer: widget.indexer,
                        ),
                      ],
                    ),
                  ),
                  // Scrolling content dissolves into the chrome through a
                  // paper fade before it reaches the bar, so nothing smears
                  // against the glass. Sits behind the bar, moves with it.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: MediaQuery.viewInsetsOf(context).bottom,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity:
                            (tab != 0 || libraryDockVisible) && !keyboardOpen
                            ? 1
                            : 0,
                        duration: Motion.time(
                          context,
                          (tab != 0 || libraryDockVisible) && !keyboardOpen
                              ? Motion.navIn
                              : Motion.navOut,
                        ),
                        curve: Curves.easeOut,
                        child: const StudliBottomFade(),
                      ),
                    ),
                  ),
                  // The floating chrome hides only for a real keyboard inset.
                  // It used to ride above the keyboard and cover the results
                  // being typed, which made the bottom of every list
                  // unreachable (V6).
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: StudliNav(
                      visible:
                          !keyboardOpen && (tab != 0 || libraryDockVisible),
                      selected: tab,
                      onTap: tapTab,
                      searchBadge: indexStatus.busy,
                      searchHasFailures: indexStatus.failed > 0,
                      progress: pager,
                      // Selection actions belong to the Library tab. An
                      // external jump to another tab must never leave Move /
                      // Star / Delete operating on a hidden subject (N01).
                      selection: tab == 0 && librarySelectionActive
                          ? libraryActions
                          : null,
                      onDragStart: beginNavDrag,
                      onDragUpdate: updateNavDrag,
                      onDragEnd: endNavDrag,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryChrome {
  _LibraryChrome(this.controller, this.selectionActive, this.actions);

  final ScrollController controller;
  final bool selectionActive;
  final StudliSelectionActions? actions;
}

class _LibraryStackObserver extends NavigatorObserver {
  final void Function(bool, bool) changed;
  final routes = <Route<dynamic>>[];
  _LibraryStackObserver(this.changed);
  Route<dynamic>? get currentPage => routes.whereType<PageRoute>().lastOrNull;
  String? get subjectId => routes
      .whereType<PageRoute>()
      .map((r) => r.settings.name)
      .whereType<String>()
      .where((name) => name.startsWith('/subject/'))
      .map((name) => name.substring('/subject/'.length))
      .lastOrNull;
  void notify() {
    final pages = routes.whereType<PageRoute>().toList();
    final hasPopup = routes.any((r) => r is PopupRoute);
    final isSubject =
        pages.lastOrNull?.settings.name?.startsWith('/subject/') ?? false;
    final dockVisible = !hasPopup && (pages.length <= 1 || isSubject);
    changed(pages.length > 1, dockVisible);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.add(route);
    notify();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.remove(route);
    notify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.remove(route);
    notify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : routes.indexOf(oldRoute);
    if (index >= 0) {
      if (newRoute == null) {
        routes.removeAt(index);
      } else {
        routes[index] = newRoute;
      }
    }
    notify();
  }
}

class _LibraryChromeScope extends InheritedWidget {
  final void Function(
    Route<dynamic>,
    ScrollController?,
    bool,
    StudliSelectionActions?,
  )
  register;
  const _LibraryChromeScope({required this.register, required super.child});
  static _LibraryChromeScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LibraryChromeScope>();
  @override
  bool updateShouldNotify(_LibraryChromeScope old) => old.register != register;
}

class _RestoredSubject extends StatefulWidget {
  final String id;
  final LibraryStore store;
  final LibraryIndexer indexer;
  final double initialScroll;
  final Future<void> Function({String? subjectId}) onAdd;
  final ValueChanged<int> onNavigate;
  const _RestoredSubject({
    required this.id,
    required this.store,
    required this.indexer,
    required this.initialScroll,
    required this.onAdd,
    required this.onNavigate,
  });
  @override
  State<_RestoredSubject> createState() => _RestoredSubjectState();
}

class _RestoredSubjectState extends State<_RestoredSubject> {
  late final subjects = widget.store.subjects();
  late final restorationOffset = widget.initialScroll;
  final controller = ScrollController();
  bool missingHandled = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Subject>>(
    future: subjects,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: EmptyState.failed(
            title: 'Subject could not load.',
            body: readableError(snapshot.error!),
            action: PressScale(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Back to Library'),
              ),
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final subject = snapshot.data!
          .where((s) => s.id == widget.id)
          .firstOrNull;
      if (subject == null) {
        if (!missingHandled) {
          missingHandled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.of(context).maybePop();
          });
        }
        return Scaffold(
          body: EmptyState.notYet(
            title: 'This subject is no longer here.',
            body: 'Return to your Library to choose another subject.',
            action: PressScale(
              child: TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Back to Library'),
              ),
            ),
          ),
        );
      }
      return MaterialsList(
        store: widget.store,
        indexer: widget.indexer,
        subject: subject,
        scrollController: controller,
        restoredScrollOffset: restorationOffset,
        onAdd: widget.onAdd,
        onNavigate: widget.onNavigate,
      );
    },
  );
}

/// The label on an add control, named for the type the list is showing.
///
/// A tab that already says "No notes yet." should not then ask which kind of
/// material to add (X1).
String addLabelFor(String? kind) => switch (kind) {
  'pdf' => 'Add PDFs',
  'note' => 'Write a note',
  'image' => 'Add images',
  _ => 'Add material',
};

/// The subject the person was last working in, if it still exists.
///
/// A note or an import started from the Library has no subject on screen, so
/// it takes this one; the editor's subject chip still changes it.
Future<String?> lastUsedSubject(LibraryStore store) async {
  final id = store.settings['lastSubject'] as String?;
  if (id == null) return null;
  final subjects = await store.subjects();
  return subjects.any((s) => s.id == id) ? id : null;
}

/// The four ways a material enters the library, in the order people reach for
/// them.
List<Widget> _materialChoices(BuildContext context, bool drafts) => [
  for (final entry in [
    ('pdf', Sketch.pdf, 'Import PDFs'),
    ('image', Sketch.image, 'Photos & screenshots'),
    ('note', Sketch.note, 'Write a note'),
    if (drafts) ('drafts', Sketch.edit, 'Resume a draft'),
    ('folder', Sketch.folder, 'Import a folder'),
  ])
    StaggerIn(
      index: const {
        'pdf': 0,
        'image': 1,
        'note': 2,
        'drafts': 3,
        'folder': 4,
      }[entry.$1]!,
      child: PressScale(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 10,
          ),
          leading: SketchIcon(entry.$2),
          title: Text(entry.$3),
          trailing: const SketchIcon(Sketch.arrow, size: 20),
          onTap: () => Navigator.pop(context, entry.$1),
        ),
      ),
    ),
];

/// One menu for everything that can enter the library.
///
/// Adding used to take two sheets - "Add to your library", then "Add
/// material" - to reach the same four types (X1).
Future<void> addMenu(
  BuildContext context,
  LibraryStore store,
  LibraryIndexer indexer, {
  String? subjectId,
  void Function(String subjectId)? onOpenSubject,
}) async {
  final subjects = await store.subjects();
  final drafts = await store.hasNewDrafts();
  if (!context.mounted) return;
  final destination = subjects.where((s) => s.id == subjectId).firstOrNull;
  final choice = await sheet<String>(
    context,
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        sheetHeader(
          context,
          destination == null
              ? 'Add to your library'
              : 'Add to ${destination.name}',
        ),
        ..._materialChoices(context, drafts),
        const Divider(),
        PressScale(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 10,
            ),
            leading: const SketchIcon(Sketch.book),
            title: const Text('Create a subject'),
            trailing: const SketchIcon(Sketch.arrow, size: 20),
            onTap: () => Navigator.pop(context, 'subject'),
          ),
        ),
        const SizedBox(height: 24),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'subject') {
    await editSubject(context, store);
    return;
  }
  await importKind(
    context,
    store,
    indexer,
    choice,
    subjectId: subjectId,
    onOpenSubject: onOpenSubject,
  );
}

/// Adds material of one kind, asking which kind only when none is implied.
///
/// A null [kind] is the "All" tab and the long-press menu: the four choices
/// stay the escape hatch for every type.
Future<void> addMaterial(
  BuildContext context,
  LibraryStore store,
  LibraryIndexer indexer, {
  String? subjectId,
  String? kind,
  void Function(String subjectId)? onOpenSubject,
}) async {
  var choice = kind;
  if (choice == null) {
    final subjects = await store.subjects();
    final drafts = await store.hasNewDrafts();
    if (!context.mounted) return;
    final destination = subjects.where((s) => s.id == subjectId).firstOrNull;
    choice = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(
            context,
            destination == null ? 'Add material' : 'Add to ${destination.name}',
          ),
          ..._materialChoices(context, drafts),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
  if (choice == null || !context.mounted) return;
  await importKind(
    context,
    store,
    indexer,
    choice,
    subjectId: subjectId,
    onOpenSubject: onOpenSubject,
  );
}

/// Runs the one action a material kind names: the note editor, or the picker
/// that matches it, then the import review.
Future<void> importKind(
  BuildContext context,
  LibraryStore store,
  LibraryIndexer indexer,
  String kind, {
  String? subjectId,
  void Function(String subjectId)? onOpenSubject,
}) async {
  if (kind == 'drafts') {
    await resumeNoteDraft(context, store);
    return;
  }
  if (kind == 'note') {
    final target = subjectId ?? await lastUsedSubject(store);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditorPage(store: store, subjectId: target),
      ),
    );
    return;
  }
  try {
    final files = kind == 'folder'
        ? await PlatformBridge.pickFolder()
        : kind == 'pdf'
        ? await PlatformBridge.pick(pdfOnly: true)
        : await PlatformBridge.pick(images: true);
    if (files.isEmpty || !context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImportPage(
          store: store,
          files: files,
          subjectId: subjectId,
          onSaved: indexer.kick,
          indexer: indexer,
          onOpenSubject: onOpenSubject,
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) feedback(context, readableError(e));
  }
}

/// "Add files", from the home-screen widget and studli://app/import: the
/// words already name files, so the document picker opens without a menu
/// (X1).
Future<void> addFiles(
  BuildContext context,
  LibraryStore store,
  LibraryIndexer indexer,
) => addMaterial(context, store, indexer, kind: 'pdf');

class LibraryHome extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  final Future<void> Function({String? subjectId}) onAdd;
  final ValueChanged<int>? onNavigate;
  final ScrollController? scrollController;
  const LibraryHome({
    super.key,
    required this.store,
    required this.indexer,
    required this.onAdd,
    this.onNavigate,
    this.scrollController,
  });
  @override
  State<LibraryHome> createState() => _LibraryHomeState();
}

class _LibraryHomeState extends State<LibraryHome>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final reorderKey = GlobalKey<SliverReorderableListState>();
  late final AnimationController cupFade = AnimationController(
    vsync: this,
    value: 1,
  );
  late final AnimationController seat = AnimationController(
    vsync: this,
    value: 1,
  );
  Set<String> seatGlide = {};
  ValueNotifier<bool>? parentLock;
  Offset? pointerOrigin;
  Size? shelfSize;
  int lastSlot = -1;
  List<Subject>? draggingSubjects;
  bool slotCheckPending = false;
  void scheduleSlotTick() {
    if (draggingId == null || slotCheckPending) return;
    slotCheckPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      slotCheckPending = false;
      if (!mounted || draggingId == null || draggingSubjects == null) return;
      final subjects = draggingSubjects!;
      final lifted = bookKeys[draggingId]?.currentContext?.findRenderObject();
      final sliver = reorderKey.currentContext?.findRenderObject();
      if (lifted is! RenderBox ||
          !lifted.hasSize ||
          sliver is! RenderSliverMultiBoxAdaptor) {
        return;
      }
      final centerY = lifted.localToGlobal(lifted.size.center(Offset.zero)).dy;
      final source = subjects.indexWhere((s) => s.id == draggingId);
      var first = subjects.length, above = 0;
      // Only mounted sliver rows are inspected, never the whole library.
      for (
        var row = sliver.firstChild;
        row != null;
        row = sliver.childAfter(row)
      ) {
        final index =
            (row.parentData! as SliverMultiBoxAdaptorParentData).index;
        if (index == null ||
            index >= subjects.length ||
            subjects[index].id == draggingId) {
          continue;
        }
        final box = bookKeys[subjects[index].id]?.currentContext
            ?.findRenderObject();
        if (box is! RenderBox || !box.hasSize) continue;
        if (index < first) first = index;
        if (box.localToGlobal(box.size.center(Offset.zero)).dy < centerY) {
          above++;
        }
      }
      if (first == subjects.length) return;
      final slot = (first - (source < first ? 1 : 0) + above).clamp(
        0,
        subjects.length - 1,
      );
      if (slot != lastSlot) {
        lastSlot = slot;
      }
    });
  }

  void restoreCup(Duration delay) {
    Future<void>.delayed(delay, () {
      if (!mounted || draggingId != null) return;
      cupFade.animateTo(
        1,
        duration: Motion.time(context, Motion.base),
        curve: Motion.easeOut,
      );
    });
  }

  void cancelDrag() {
    reorderKey.currentState?.cancelReorder();
    parentLock?.value = false;
    draggingSubjects = null;
    if (mounted) restoreCup(Duration.zero);
    if (mounted && draggingId != null) setState(() => draggingId = null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) cancelDrag();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    parentLock = PagerLock.of(context);
    final size = MediaQuery.sizeOf(context);
    if (shelfSize != null && shelfSize != size) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) cancelDrag();
      });
    }
    shelfSize = size;
  }

  late Future<List<Subject>> subjectsFuture = widget.store.subjects();
  @override
  void initState() {
    super.initState();
    widget.store.subjectsNotifier.addListener(reloadSubjects);
    widget.scrollController?.addListener(scheduleSlotTick);
    WidgetsBinding.instance.addObserver(this);
    seat.addStatusListener((status) {
      if (status.isCompleted && seatGlide.isNotEmpty && mounted) {
        setState(() => seatGlide = {});
      }
    });
  }

  void reloadSubjects() {
    if (mounted) {
      setState(() {
        subjectsFuture = widget.store.subjects();
      });
    }
  }

  @override
  void dispose() {
    widget.store.subjectsNotifier.removeListener(reloadSubjects);
    widget.scrollController?.removeListener(scheduleSlotTick);
    WidgetsBinding.instance.removeObserver(this);
    parentLock?.value = false;
    cupFade.dispose();
    seat.dispose();
    super.dispose();
  }

  LibraryStore get store => widget.store;
  LibraryIndexer get indexer => widget.indexer;
  Future<void> Function({String? subjectId}) get onAdd => widget.onAdd;
  ValueChanged<int>? get onNavigate => widget.onNavigate;
  List<Subject>? dragOrder;
  String? draggingId;
  bool dragged = false;
  bool openingSubject = false;
  final bookKeys = <String, GlobalKey>{};
  Future<void> reorder(int from, int to, List<Subject> current) async {
    final next = [...current];
    next.insert(to, next.removeAt(from));
    setState(() {
      dragOrder = next;
      dragged = true;
    });
    if (from == 0 && to > 0) {
      seatGlide = current.sublist(1, to + 1).map((s) => s.id).toSet();
      seat.duration = Motion.time(context, Motion.slow);
      seat
        ..value = 0
        ..forward();
    }
    restoreCup(Duration.zero);
    try {
      await store.reorderSubjects(next.map((s) => s.id).toList());
      if (!mounted) return;
      setState(() {
        subjectsFuture = Future.value(next);
        dragOrder = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => dragOrder = null);
      feedback(context, readableError(error));
    }
  }

  Widget draggableBook(
    BuildContext context,
    Subject subject,
    int index,
    List<Subject> subjects,
  ) => ReorderableDelayedDragStartListener(
    key: ValueKey(subject.id),
    index: index,
    child: RepaintBoundary(
      child: AnimatedOpacity(
        duration: Motion.time(context, Motion.fast),
        opacity: draggingId != null && draggingId != subject.id ? .68 : 1,
        child: KeyedSubtree(
          key: bookKeys.putIfAbsent(subject.id, () => GlobalKey()),
          child: Semantics(
            onLongPress: () => anchoredActions(subject),
            child: SubjectBook(
              subject: subject,
              position: 0,
              onTap: () => open(context, subject),
              onLongPress: () => anchoredActions(subject),
            ),
          ),
        ),
      ),
    ),
  );

  _CupPlacement? cupPlacement(BuildContext context, Subject first) {
    if (MediaQuery.textScalerOf(context).scale(18) > 24) return null;
    final rowW =
        math.min(MediaQuery.sizeOf(context).width, _shelfMaxWidth) - 48;
    final long = first.name.length > 31;
    final cardH = long ? 78.0 : 64.0;
    final outer = math.min(rowW, cardH * 338 / 62);
    final cardW = outer - 4;
    final scale = (cardW / 349).clamp(.88, 1.06).toDouble();
    final boxH = 62 * scale;
    final boxW = boxH * 300 / 260;
    final unit = boxH / 260;
    final artScale = math.min(cardW / 338, cardH / 62);
    final artPad = (cardH - 62 * artScale) / 2 + 4.6 * artScale;
    const shadowDrop = 5.5;
    const headroom = 4.0;
    final reserve = headroom + 239 * unit - artPad - shadowDrop;
    final cardRight = (rowW - outer) / 2 + cardW;
    final right = rowW - cardRight + 48 * scale - boxW / 2;
    final itemH = reserve + cardH + 4;
    final alignY = (reserve + cardH / 2 - itemH / 2) / (itemH / 2);
    return _CupPlacement(
      boxW: boxW,
      boxH: boxH,
      top: headroom,
      right: right,
      reserve: reserve,
      cardAlign: Alignment(0, alignY),
    );
  }

  Future<void> anchoredActions(Subject subject) async {
    // The lift already buzzed when the book was picked up (M3); a second
    // buzz here made every long press feel like two events.
    final action = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, subject.name),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  height: 36,
                  child: StoryArt(
                    subject.cover == 'ink'
                        ? 'screen-09d-3'
                        : subject.cover == 'orange'
                        ? 'screen-09d-5'
                        : 'screen-09d-7',
                    fixedColors: true,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        subject.name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${countLabel(subject.count, 'material')}${subject.newCount > 0 ? ' · ${subject.newCount} new' : ''}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.book),
              title: const Text('Open subject'),
              onTap: () => Navigator.pop(context, 'open'),
              minVerticalPadding: 12,
            ),
          ),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.edit),
              title: const Text('Edit subject'),
              onTap: () => Navigator.pop(context, 'rename'),
              minVerticalPadding: 12,
            ),
          ),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.add),
              title: const Text('Add material'),
              onTap: () => Navigator.pop(context, 'add'),
              minVerticalPadding: 12,
            ),
          ),
          PressScale(
            child: ListTile(
              leading: SketchIcon(
                Sketch.trash,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete subject',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
              minVerticalPadding: 12,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'open':
        await open(context, subject);
      case 'rename':
        await editSubject(context, store, subject: subject);
      case 'add':
        await onAdd(subjectId: subject.id);
      case 'delete':
        await deleteSubjectFlow(context, store, subject);
    }
  }

  Future<void> open(BuildContext context, Subject s) async {
    if (openingSubject || !mounted) return;
    openingSubject = true;
    FocusManager.instance.primaryFocus?.unfocus();
    // The subject on screen is the context for anything started from the
    // Library, so a note or import begun without one uses this.
    unawaited(store.setSetting('lastSubject', s.id, notify: false));
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          settings: RouteSettings(name: '/subject/${s.id}'),
          builder: (_) => MaterialsList(
            store: store,
            indexer: indexer,
            subject: s,
            onAdd: onAdd,
            onNavigate: onNavigate,
          ),
        ),
      );
    } finally {
      openingSubject = false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Subject>>(
    future: subjectsFuture,
    builder: (context, snapshot) {
      final subjects = dragOrder ?? snapshot.data ?? [];
      final cup = subjects.isEmpty
          ? null
          : cupPlacement(context, subjects.first);
      return BookShelf(
        reorderKey: reorderKey,
        onPointerDown: (event) => pointerOrigin = event.position,
        onPointerMove: (event) {
          if (draggingId == null || pointerOrigin == null) return;
          if ((event.position - pointerOrigin!).distance > Motion.intent) {
            dragged = true;
          }
          scheduleSlotTick();
        },
        onCancel: cancelDrag,
        scrollController: widget.scrollController,
        onReorderItem: (from, to) => reorder(from, to, subjects),
        onReorderStart: (index) {
          PagerLock.of(context)?.value = true;
          if (subjects.isNotEmpty && subjects[index].id == subjects.first.id) {
            cupFade.animateTo(
              0,
              duration: Motion.time(context, Motion.fast),
              curve: Motion.easeOut,
            );
          }
          setState(() {
            draggingId = subjects[index].id;
            draggingSubjects = subjects;
            lastSlot = index;
            dragged = false;
          });
          Haptics.pickUp(context);
        },
        onReorderEnd: (target) {
          PagerLock.of(context)?.value = false;
          final id = draggingId;
          final from = subjects.indexWhere((s) => s.id == id);
          final finalSlot = target > from ? target - 1 : target;
          final shouldOpen = !dragged && from == finalSlot;
          final takesShelf =
              id != null &&
              subjects.isNotEmpty &&
              subjects.first.id != id &&
              finalSlot == 0;
          setState(() {
            draggingId = null;
            draggingSubjects = null;
          });
          if (takesShelf) cupFade.value = 0;
          if (shouldOpen) restoreCup(Motion.base);
          Haptics.drop(context);
          // No movement: releasing the lifted book opens its local menu.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && shouldOpen && id != null) {
              anchoredActions(subjects.firstWhere((s) => s.id == id));
            }
          });
        },
        proxyDecorator: (child, index, animation) {
          final anchored = index == 0 && cup != null ? cup : null;
          return AnimatedBuilder(
            animation: animation,
            child: child,
            builder: (context, child) {
              final t = Motion.reduced(context)
                  ? 0.0
                  : Motion.easeOut.transform(animation.value);
              return Transform.rotate(
                angle: -.0314 * t,
                alignment: anchored?.cardAlign ?? Alignment.center,
                child: Transform.scale(
                  scale: 1 + (Motion.reorderScale - 1) * t,
                  alignment: anchored?.cardAlign ?? Alignment.center,
                  child: Material(
                    color: Colors.transparent,
                    child: CustomPaint(
                      painter: BookLiftShadow(
                        t,
                        Theme.of(context).colorScheme.onSurface,
                        anchored?.reserve ?? 0.0,
                      ),
                      child: child,
                    ),
                  ),
                ),
              );
            },
          );
        },
        key: const PageStorageKey('library'),
        padding: EdgeInsets.only(bottom: listBottomPadding(context)),
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeading(
              'Library',
              leading: HeaderMonogram(key: HeaderMonogram.headerKey),
              subtitle: subjects.isEmpty
                  ? null
                  : '${countLabel(subjects.length, 'subject')} · ${countLabel(subjects.fold<int>(0, (n, s) => n + s.count), 'material')}',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClassroomLibraryShortcut(store: store, indexer: indexer),
                  SketchButton(
                    Sketch.add,
                    label: 'Add to your library',
                    onPressed: () => addMenu(context, store, indexer),
                  ),
                ],
              ),
            ),
            SearchEntry(
              'Search your library',
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => SearchPage(
                    store: store,
                    indexer: indexer,
                    childRoute: true,
                  ),
                ),
              ),
            ),
            ContinueCard(store: store, indexer: indexer),
            TimetableStrip(store: store),
            if (snapshot.hasError)
              EmptyState.failed(
                title: 'Your shelf needs another try.',
                body: readableError(snapshot.error!),
              )
            else if (!snapshot.hasData)
              const Padding(padding: EdgeInsets.all(24), child: DelayedLoader())
            else if (subjects.isEmpty) ...[
              EmptyState.notYet(
                title: 'No subjects yet.',
                body: 'PDFs, screenshots and notes you keep live here.',
                action: PressScale(
                  child: FilledButton(
                    onPressed: () => editSubject(context, store),
                    child: const Text('Create a subject'),
                  ),
                ),
              ),
              PressScale(
                child: TextButton(
                  onPressed: () => chooseRestore(context, store),
                  child: const Text('Restore a saved library'),
                ),
              ),
            ],
          ],
        ),
        footer: Column(
          children: [
            if (subjects.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: PressScale(
                        child: TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AllSubjectsPage(
                                store: store,
                                indexer: indexer,
                                onOpen: (s) => open(context, s),
                              ),
                            ),
                          ),
                          // The shelf already shows every subject, so a
                          // "View all N" row implied hidden content (V3).
                          // This entry names the action it performs: find one
                          // subject by name.
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AppIcon(AppIcons.search, size: 20),
                              const SizedBox(width: 8),
                              const Text('Find a subject'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        children: [
          for (final e in subjects.indexed)
            Padding(
              key: ValueKey(e.$2.id),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: StaggerIn(
                index: e.$1,
                delay: const Duration(milliseconds: 30),
                maxDelay: const Duration(milliseconds: 300),
                travel: 12,
                child: AnimatedBuilder(
                  animation: seat,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(
                      0,
                      seatGlide.contains(e.$2.id)
                          ? (Motion.easeOut.transform(seat.value) - 1) *
                                (cup?.reserve ?? 0)
                          : 0,
                    ),
                    child: child,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(
                          top: e.$1 == 0 && cup != null ? cup.reserve : 0,
                        ),
                        child: draggableBook(context, e.$2, e.$1, subjects),
                      ),
                      if (e.$1 == 0 && cup != null)
                        Positioned(
                          top: cup.top,
                          right: cup.right,
                          width: cup.boxW,
                          height: cup.boxH,
                          child: AnimatedBuilder(
                            animation: cupFade,
                            child: const TeaCup(),
                            builder: (context, child) {
                              final v = cupFade.value;
                              return IgnorePointer(
                                ignoring: v < .99,
                                child: Opacity(
                                  opacity: v,
                                  child: Transform.translate(
                                    offset: Offset(0, (1 - v) * -5),
                                    child: child,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class AllSubjectsPage extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  final ValueChanged<Subject> onOpen;
  const AllSubjectsPage({
    super.key,
    required this.store,
    required this.indexer,
    required this.onOpen,
  });
  @override
  State<AllSubjectsPage> createState() => _AllSubjectsPageState();
}

class _AllSubjectsPageState extends State<AllSubjectsPage> {
  final query = TextEditingController();
  late Future<List<Subject>> subjects = widget.store.subjects();

  @override
  void initState() {
    super.initState();
    widget.store.subjectsNotifier.addListener(reload);
  }

  @override
  void dispose() {
    widget.store.subjectsNotifier.removeListener(reload);
    query.dispose();
    super.dispose();
  }

  void reload() {
    if (!mounted) return;
    setState(() => subjects = widget.store.subjects());
  }

  void clearQuery() {
    query.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final needle = normalize(query.text);
    return Scaffold(
      appBar: AppBar(
        // The page lists subjects, so it also needs the entry point for
        // putting something on a subject (X1).
        actions: [
          SketchButton(
            Sketch.add,
            label: 'Add to your library',
            onPressed: () => addMenu(context, widget.store, widget.indexer),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: ListView(
        // The keyboard covers the bottom of this page, so the last subject
        // needs room to clear it (V6).
        padding: EdgeInsets.only(bottom: listBottomPadding(context)),
        children: [
          const PageHeading('All subjects.'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TextField(
              controller: query,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Find a subject',
                // Center needs a width factor: without it the wrapper grows to
                // the 48 slot, stretches the 20px glyph and zeroes the input.
                prefixIcon: const Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: AppIcon(AppIcons.search, size: 20),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 48,
                  minHeight: 48,
                ),
                // A search that cannot be emptied is a dead end (V2).
                suffixIcon: needle.isEmpty
                    ? null
                    : AppIconButton(
                        icon: AppIcons.close,
                        semanticLabel: 'Clear search',
                        size: 20,
                        onPressed: clearQuery,
                      ),
              ),
              onChanged: (v) => setState(() {}),
            ),
          ),
          FutureBuilder<List<Subject>>(
            future: subjects,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return EmptyState.failed(
                  title: 'Your shelf needs another try.',
                  body: readableError(snapshot.error!),
                );
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: DelayedLoader(),
                );
              }
              final all = snapshot.data!;
              if (all.isEmpty) {
                return EmptyState.notYet(
                  title: 'No subjects yet.',
                  body: 'PDFs, screenshots and notes you keep live here.',
                  action: PressScale(
                    child: FilledButton(
                      onPressed: () async {
                        await editSubject(context, widget.store);
                        reload();
                      },
                      child: const Text('Create a subject'),
                    ),
                  ),
                );
              }
              final matches = all
                  .where((s) => normalize(s.name).contains(needle))
                  .toList();
              if (matches.isEmpty) {
                return EmptyState.noMatch(
                  query: query.text.trim(),
                  noun: 'subject',
                  body: 'Try another word, or clear the search.',
                  onReset: clearQuery,
                );
              }
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    for (final s in matches)
                      SubjectBook(
                        subject: s,
                        compact: true,
                        onTap: () => widget.onOpen(s),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class MaterialsList extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  final Subject? subject;
  final bool favorites;
  final Future<void> Function({String? subjectId}) onAdd;
  final ValueChanged<int>? onNavigate;
  final ScrollController? scrollController;
  final double restoredScrollOffset;
  const MaterialsList({
    super.key,
    required this.store,
    required this.indexer,
    this.subject,
    this.favorites = false,
    required this.onAdd,
    this.onNavigate,
    this.scrollController,
    this.restoredScrollOffset = 0,
  });
  @override
  State<MaterialsList> createState() => _MaterialsListState();
}

class _SubjectEmptyState extends StatelessWidget {
  const _SubjectEmptyState({
    super.key,
    required this.type,
    required this.onAdd,
  });

  final String? type;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final details = switch (type) {
      'pdf' => (
        asset: 'studli-empty-pdfs',
        title: 'No PDFs yet.',
        body: 'Add lecture slides, papers and past exams to read offline.',
      ),
      'note' => (
        asset: 'studli-empty-notes',
        title: 'No notes yet.',
        body: 'Write a quick note and it stays with this subject.',
      ),
      'image' => (
        asset: 'studli-empty-images',
        title: 'No images yet.',
        body: 'Screenshots and photos of your notes will show up here.',
      ),
      _ => (
        asset: 'studli-empty-all',
        title: 'Nothing here yet.',
        body:
            'Everything you add to this subject lands here: PDFs, images and notes.',
      ),
    };
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 24),
      child: Column(
        children: [
          ThemedStudliArt(details.asset, width: 172),
          const SizedBox(height: 24),
          Text(
            details.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4,
            ),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 270),
            child: Text(
              details.body,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                height: 1.48,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: PressScale(
              child: FilledButton(
                onPressed: onAdd,
                child: Text(addLabelFor(type)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A quiet list skeleton: the shape of the rows that are about to arrive,
/// so the subject never shows a blank screen while the database answers
/// (L2).
class _MaterialsSkeleton extends StatelessWidget {
  const _MaterialsSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bar = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: .08),
      scheme.surface,
    );
    Widget line(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: bar,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < 6; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(24, 24),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        line(i.isEven ? 168 : 132, 14),
                        const SizedBox(height: 8),
                        line(i.isEven ? 104 : 76, 11),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FavoriteExit extends StatelessWidget {
  final bool removing;
  final Widget child;
  const _FavoriteExit({required this.removing, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: removing ? 1 : 0),
    duration: Motion.time(context, const Duration(milliseconds: 220)),
    curve: Curves.linear,
    child: IgnorePointer(
      ignoring: removing,
      child: ExcludeSemantics(excluding: removing, child: child),
    ),
    builder: (context, value, child) {
      final opacity = 1 - (value / .65).clamp(0.0, 1.0);
      final collapse = ((value - .18) / .82).clamp(0.0, 1.0);
      return ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1 - Curves.easeInOutCubic.transform(collapse),
          child: Opacity(opacity: opacity, child: child),
        ),
      );
    },
  );
}

class _MaterialsListState extends State<MaterialsList> {
  late final restorationOffset = widget.restoredScrollOffset;
  bool scrollRestored = false;
  void restoreScrollAfterLoad() {
    if (scrollRestored || restorationOffset <= 0) return;
    scrollRestored = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = subjectScroll ?? widget.scrollController;
      if (controller?.positions.length == 1 &&
          controller!.position.hasContentDimensions) {
        controller.jumpTo(
          restorationOffset.clamp(
            controller.position.minScrollExtent,
            controller.position.maxScrollExtent,
          ),
        );
      }
    });
  }

  late final ScrollController? subjectScroll = widget.subject == null
      ? null
      : widget.scrollController ?? ScrollController();
  _LibraryChromeScope? chrome;
  ModalRoute<dynamic>? chromeRoute;
  bool? reportedSelection;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    chrome = _LibraryChromeScope.of(context);
    chromeRoute = ModalRoute.of(context);
    reportChrome();
  }

  void reportChrome() {
    final scope = chrome;
    final route = chromeRoute;
    final controller = subjectScroll;
    if (scope == null || route == null || controller == null) return;
    final selecting = selected.isNotEmpty;
    // The count chip lives in the nav bar, which is a different widget: it
    // can only be republished outside this build, or the chip lags a
    // selection behind (it used to be written straight from build()).
    final count = selected.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && selectionCount.value != count) {
        selectionCount.value = count;
      }
    });
    if (reportedSelection == selecting) return;
    reportedSelection = selecting;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        scope.register(route, controller, selecting, selectionActions);
      }
    });
  }

  late Future<List<MaterialItem>> materialsFuture = loadMaterials();

  /// Counts loads so the disk probe below belongs to the list on screen.
  int loadToken = 0;
  int verifiedToken = -1;

  /// Files that are no longer on this device, resolved after the first frame
  /// so the list is never held up by the disk (L2).
  final missing = <String>{};

  Future<List<MaterialItem>> loadMaterials() {
    loadToken++;
    // A fresh load re-checks every file, so yesterday's verdict is dropped
    // (a relinked file must not stay labelled unavailable).
    missing.clear();
    return widget.store.materials(
      subjectId: widget.subject?.id,
      favorites: widget.favorites,
      type: type,
      sort: sort,
      limit: limit + 1,
      titleQuery: widget.favorites ? favoritesSearch.text : '',
      verifyFiles: false,
    );
  }

  /// Asks the disk which files are gone, then updates the affected rows.
  void verifyFiles(List<MaterialItem> items) {
    final token = loadToken;
    unawaited(() async {
      final gone = await widget.store.missingFileIds(items);
      if (!mounted || token != loadToken || gone.isEmpty) return;
      setState(() => missing.addAll(gone));
    }());
  }

  /// One gesture, one buzz (M2). Picking the first file lifts the selection
  /// mode; every later toggle is a tick. The checkbox and the row share this
  /// path, so neither can buzz twice.
  bool _openingReader = false;

  Future<void> _openReader(MaterialItem item) async {
    if (_openingReader || ModalRoute.isCurrentOf(context) == false) return;
    if (selected.isNotEmpty) {
      toggleSelection(item);
      return;
    }
    _openingReader = true;
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => ReaderPage(
            store: widget.store,
            indexer: widget.indexer,
            item: item,
          ),
        ),
      );
    } finally {
      _openingReader = false;
    }
  }

  void toggleSelection(MaterialItem item) {
    if (selected.isEmpty) {
      Haptics.pickUp(context);
    } else {
      Haptics.checkbox(context);
    }
    setState(
      () => selected.contains(item.id)
          ? selected.remove(item.id)
          : selected.add(item.id),
    );
  }

  final collapse = ValueNotifier(0.0);
  final appeared = <String>{};
  final removingFavorites = <String>{};
  late Subject? currentSubject = widget.subject;
  String? type;

  /// Owns the add action before its picker can yield to a second tap (M2).
  bool adding = false;
  late String sort =
      widget.store.settings['sort:${widget.subject?.id}'] as String? ?? 'added';
  int limit = 60;
  final selected = <String>{};
  final selectionCount = ValueNotifier<int>(0);
  late final StudliSelectionActions selectionActions = StudliSelectionActions(
    count: selectionCount,
    onMove: () => bulk('move'),
    onStar: () => bulk('star'),
    onDelete: () => bulk('delete'),
  );

  /// The Favorites search field. A controller, so the empty state can put
  /// every favorite back without a page reload (U3).
  final favoritesSearch = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.subject != null) {
      unawaited(
        ClassroomSyncRepository(
          widget.store,
        ).markSubjectSeen(widget.subject!.id),
      );
    }
    widget.store.subjectsNotifier.addListener(changed);
    widget.indexer.progressNotifier.addListener(indexingProgress);
  }

  Timer? _indexRefresh, _favoriteDebounce;

  void indexingProgress() {
    if (!mounted || _indexRefresh != null) return;
    // Extraction can finish many pages per second. Coalesce its updates so
    // repeated list queries and file checks do not compete with the reader.
    _indexRefresh = Timer(const Duration(milliseconds: 700), () {
      _indexRefresh = null;
      if (!mounted) return;
      final current = materialsFuture;
      current.then((list) {
        if (!mounted || current != materialsFuture) return;
        if (list.any((m) => m.state == 'indexing' || m.state == 'queued')) {
          setState(() => materialsFuture = loadMaterials());
        }
      }, onError: (Object _, StackTrace _) {});
    });
  }

  void changed() {
    if (mounted) {
      setState(() {
        materialsFuture = loadMaterials();
      });
    }
    if (widget.subject != null) refreshSubject();
  }

  Future<void> refreshSubject() async {
    final subjects = await widget.store.subjects();
    if (!mounted) return;
    final found = subjects.where((s) => s.id == widget.subject!.id);
    if (found.isEmpty) {
      Navigator.maybePop(context);
    } else {
      setState(() => currentSubject = found.first);
    }
  }

  @override
  void dispose() {
    collapse.dispose();
    selectionCount.dispose();
    _favoriteDebounce?.cancel();
    favoritesSearch.dispose();
    if (subjectScroll != widget.scrollController) subjectScroll?.dispose();
    final scope = chrome;
    final route = chromeRoute;
    if (scope != null && route != null && subjectScroll != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        scope.register(route, null, false, null);
      });
    }
    _indexRefresh?.cancel();
    widget.store.subjectsNotifier.removeListener(changed);
    widget.indexer.progressNotifier.removeListener(indexingProgress);
    super.dispose();
  }

  Future<void> removeFavorite(MaterialItem item) async {
    if (!removingFavorites.add(item.id)) return;
    setState(() {});
    try {
      await toggleFavoriteWithUndo(context, widget.store, item);
    } catch (error) {
      if (mounted) feedback(context, readableError(error));
      removingFavorites.remove(item.id);
      if (mounted) setState(() {});
      return;
    }
    removingFavorites.remove(item.id);
  }

  void navigate(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.onNavigate != null) {
      widget.onNavigate!(i);
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// Adds material from this list.
  ///
  /// A visible type tab already states the intent, so that type goes straight
  /// to its own picker or to the note editor. With no tab chosen, the four
  /// choices stay available (X1).
  Future<void> add() async {
    if (adding) return;
    adding = true;
    try {
      final subject = widget.subject;
      if (subject == null) {
        await widget.onAdd();
        return;
      }
      await addMaterial(
        context,
        widget.store,
        widget.indexer,
        subjectId: subject.id,
        kind: type,
      );
    } finally {
      adding = false;
    }
  }

  Future<void> sorting() async {
    // Choosing a sort is a reversible view change, so it applies on tap. An
    // Apply button asked people to confirm what they had just chosen.
    final chosen = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Sort'),
          for (final e in [
            ('added', 'Recently added'),
            ('title', 'Name A to Z'),
            ('size', 'File size'),
            ('type', 'File type'),
          ])
            PressScale(
              child: ListTile(
                title: Text(e.$2),
                trailing: sort == e.$1 ? const SketchIcon(Sketch.check) : null,
                onTap: () => Navigator.pop(context, e.$1),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (chosen == null || !mounted || chosen == sort) return;
    setState(() {
      sort = chosen;
      limit = 60;
      materialsFuture = loadMaterials();
    });
    await widget.store.setSetting('sort:${widget.subject?.id}', chosen);
  }

  Future<void> bulk(String action) async {
    final ids = selected.toList();
    try {
      if (action == 'move') {
        String? destination;
        final ok = await sheet<bool>(
          context,
          StatefulBuilder(
            builder: (context, set) => Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  sheetHeader(
                    context,
                    'Move ${countLabel(ids.length, 'material')}',
                  ),
                  SubjectSelector(
                    store: widget.store,
                    value: destination,
                    onChanged: (v) => set(() => destination = v),
                  ),
                  PressScale(
                    child: FilledButton(
                      onPressed: destination == null
                          ? null
                          : () => Navigator.pop(context, true),
                      child: const Text('Move materials'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        if (ok != true) return;
        await widget.store.bulkItems(ids, subjectId: destination);
      } else if (action == 'star') {
        await widget.store.bulkItems(ids, favorite: true);
      } else {
        final ok = await studliDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Delete ${countLabel(ids.length, 'material')}?'),
            content: const Text(
              'This removes their Studli copies. The originals are untouched.',
            ),
            actions: [
              PressScale(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep them'),
                ),
              ),
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete materials'),
                ),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await widget.store.bulkItems(ids, delete: true);
        if (mounted) {
          feedback(
            context,
            '${countLabel(ids.length, 'material')} deleted.',
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                await widget.store.bulkItems(ids, undo: true);
              },
            ),
          );
        }
      }
      if (mounted) setState(() => selected.clear());
    } catch (e) {
      if (mounted) feedback(context, readableError(e));
    }
  }

  /// The name of a material type, for copy that talks about one kind.
  String _typeName(String kind) => switch (kind) {
    'pdf' => 'PDFs',
    'note' => 'notes',
    'image' => 'images',
    _ => 'materials',
  };

  /// The Favorites pane says which of its three situations it is in: nothing
  /// saved yet, a search that hid everything, or a type filter that hid
  /// everything. Each one names the way back instead of showing the "star a
  /// file" invitation while a filter is active (U3).
  Widget _favoritesEmpty() {
    final needle = favoritesSearch.text.trim();
    if (needle.isNotEmpty) {
      return EmptyState.noMatch(
        key: const ValueKey('materials-empty'),
        query: needle,
        body: 'Try another word, or clear the search to see every favorite.',
        onReset: () => setState(() {
          _favoriteDebounce?.cancel();
          favoritesSearch.clear();
          limit = 60;
          materialsFuture = loadMaterials();
        }),
      );
    }
    if (type != null) {
      return EmptyState(
        key: const ValueKey('materials-empty'),
        title: 'No ${_typeName(type!)} in your favorites.',
        body: 'The type filter is hiding them.',
        reason: EmptyReason.nothingMatched,
        icon: Sketch.heart,
        onReset: () => setState(() {
          type = null;
          appeared.clear();
          materialsFuture = loadMaterials();
        }),
        resetLabel: 'Show all types',
      );
    }
    return EmptyState.notYet(
      key: const ValueKey('materials-empty'),
      title: 'No favorites yet.',
      body: 'Star a file to find it here.',
      icon: Sketch.heart,
      action: PressScale(
        child: FilledButton(
          onPressed: () => widget.onNavigate?.call(0),
          child: const Text('Browse my library'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    reportChrome();
    final body = FutureBuilder<List<MaterialItem>>(
      future: materialsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasData &&
            snapshot.connectionState == ConnectionState.done) {
          restoreScrollAfterLoad();
          // The disk probe runs once per load, after the list is on screen.
          if (verifiedToken != loadToken) {
            verifiedToken = loadToken;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) verifyFiles(snapshot.data!);
            });
          }
        }
        final hasMore = (snapshot.data?.length ?? 0) > limit;
        final items = (snapshot.data ?? []).take(limit).toList();
        final header = <Widget>[
          PageHeading(
            selected.isNotEmpty
                ? '${selected.length} selected'
                : widget.favorites
                ? 'Favourites'
                : currentSubject?.name ?? 'Materials',
            subjectId: selected.isEmpty ? currentSubject?.id : null,
            subtitle: widget.favorites
                ? countLabel(items.length, 'favorite')
                : '${countLabel(currentSubject?.count ?? 0, 'material')}${(currentSubject?.noteCount ?? 0) > 0 ? ' · ${countLabel(currentSubject!.noteCount, 'note')}' : ''}',
            // The app bar keeps the single add affordance (V4): a second
            // "+" in the heading was the same action twice on one screen.
          ),
          if (widget.favorites)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: favoritesSearch,
                decoration: InputDecoration(
                  hintText: 'Search favorites',
                  // A search that cannot be emptied is a dead end.
                  suffixIcon: favoritesSearch.text.trim().isEmpty
                      ? null
                      : AppIconButton(
                          icon: AppIcons.close,
                          semanticLabel: 'Clear search',
                          size: 20,
                          onPressed: () => setState(() {
                            _favoriteDebounce?.cancel();
                            favoritesSearch.clear();
                            limit = 60;
                            materialsFuture = loadMaterials();
                          }),
                        ),
                ),
                onChanged: (v) {
                  _favoriteDebounce?.cancel();
                  setState(() {});
                  _favoriteDebounce = Timer(
                    v.isEmpty
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    () {
                      if (!mounted) return;
                      setState(() {
                        limit = 60;
                        materialsFuture = loadMaterials();
                      });
                    },
                  );
                },
              ),
            )
          else
            SearchEntry(
              'Search this subject',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SearchPage(
                    store: widget.store,
                    indexer: widget.indexer,
                    subject: currentSubject,
                    childRoute: true,
                  ),
                ),
              ),
            ),
          if (currentSubject != null)
            SubjectClassroomSyncRow(
              store: widget.store,
              subject: currentSubject!,
            ),
          const SizedBox(height: 12),
          TypeFilters(
            value: type,
            onChanged: (v) => setState(() {
              type = v;
              limit = 60;
              appeared.clear();
              materialsFuture = loadMaterials();
            }),
          ),
          if (snapshot.hasError)
            EmptyState(
              title: 'Files could not load.',
              body: readableError(snapshot.error!),
            )
          else if (!snapshot.hasData)
            const _MaterialsSkeleton(),
          if (snapshot.hasData && items.isEmpty)
            widget.favorites
                ? _favoritesEmpty()
                : _SubjectEmptyState(
                    key: const ValueKey('materials-empty'),
                    type: type,
                    onAdd: add,
                  ),
        ];
        final positions = {
          for (var i = 0; i < items.length; i++)
            ValueKey(items[i].id): header.length + i,
        };
        return ListView.builder(
          controller: subjectScroll ?? widget.scrollController,
          // Platform-adaptive: Android clamps, iOS bounces. The cover-pull
          // animation listens to OverscrollNotification, which both emit, so
          // the custom affordance survives the platform default.
          physics: AlwaysScrollableScrollPhysics(
            parent: ScrollConfiguration.of(context).getScrollPhysics(context),
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(
            bottom: widget.subject != null && widget.onNavigate == null
                ? listBottomPadding(context, chrome: 24)
                : listBottomPadding(context),
          ),
          itemCount: header.length + items.length + (hasMore ? 1 : 0),
          findChildIndexCallback: (key) => positions[key],
          itemBuilder: (_, i) {
            if (i < header.length) return header[i];
            final index = i - header.length;
            if (index == items.length) {
              return PressScale(
                child: TextButton(
                  onPressed: () => setState(() {
                    limit += 60;
                    materialsFuture = loadMaterials();
                  }),
                  child: const Text('Show more files'),
                ),
              );
            }
            final item = items[index];
            return Column(
              key: ValueKey(item.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.favorites &&
                    (index == 0 ||
                        items[index - 1].subjectId != item.subjectId))
                  SectionLabel(
                    item.subjectName,
                    key: ValueKey('heading:${item.subjectId}'),
                  ),
                StaggerIn(
                  index: index,
                  delay: const Duration(milliseconds: 24),
                  maxDelay: const Duration(milliseconds: 120),
                  travel: 16,
                  animate: appeared.add(item.id),
                  child: _FavoriteExit(
                    removing: removingFavorites.contains(item.id),
                    child: MaterialRow(
                      key: ValueKey(item.id),
                      item: missing.contains(item.id)
                          ? item.withState('missing')
                          : item,
                      selected: selected.contains(item.id),
                      selectionMode: selected.isNotEmpty,
                      onSelect: () {
                        if (widget.favorites) {
                          materialActions(
                            context,
                            widget.store,
                            widget.indexer,
                            item,
                          );
                          return;
                        }
                        toggleSelection(item);
                      },
                      onOpen: () => _openReader(item),
                      onFavorite: () => widget.favorites
                          ? removeFavorite(item)
                          : toggleFavoriteWithUndo(context, widget.store, item),
                      onMore: () => materialActions(
                        context,
                        widget.store,
                        widget.indexer,
                        item,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    if (widget.subject == null) return body;
    return PopScope(
      canPop: selected.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && mounted && selected.isNotEmpty) {
          setState(() => selected.clear());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          // The page heading below carries the subject name as the heading,
          // so the app bar's morphing title stays decoration and the name is
          // announced once (AX2).
          excludeHeaderSemantics: true,
          title: ValueListenableBuilder<double>(
            valueListenable: collapse,
            builder: (context, t, _) {
              // The heading below already names the subject. The app bar
              // takes over the name only once that heading scrolls away.
              final into = ((t - .5) / .5).clamp(0.0, 1.0);
              return Opacity(
                opacity: into,
                child: Transform.translate(
                  offset: Offset(0, 6 * (1 - into)),
                  child: Text(
                    currentSubject!.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              );
            },
          ),
          // While a selection is active, the leading control becomes the
          // explicit way out of that temporary mode. Other
          // subject actions step aside so Add / Sort cannot be mistaken for
          // selection actions.
          leading: selected.isNotEmpty
              ? SketchButton(
                  Sketch.check,
                  label: 'Done',
                  onPressed: () => setState(() => selected.clear()),
                )
              : SketchButton(
                  Sketch.back,
                  label: 'Back',
                  onPressed: () => Navigator.pop(context),
                ),
          actions: selected.isNotEmpty
              ? const []
              : [
                  SketchButton(
                    Sketch.reorder,
                    label: 'Sort',
                    onPressed: sorting,
                  ),
                  SketchButton(
                    Sketch.more,
                    label: 'Manage subject',
                    onPressed: () =>
                        manageSubject(context, widget.store, currentSubject!),
                  ),
                  SketchButton(
                    Sketch.add,
                    label: addLabelFor(type),
                    onPressed: add,
                  ),
                ],
        ),
        body: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.axis == Axis.vertical && n.depth == 0) {
              collapse.value = (n.metrics.pixels / 120).clamp(0, 1);
            }
            return false;
          },
          child: body,
        ),
        // Selection actions live in the shell's floating bar: the tab bar
        // morphs in place into Move / Star / Delete while a selection is
        // active (see StudliNav.selection), so no second bar ever overlaps.
        bottomNavigationBar: widget.onNavigate == null
            ? StudliNav(selected: 0, onTap: navigate)
            : null,
      ),
    );
  }
}

class _CupPlacement {
  const _CupPlacement({
    required this.boxW,
    required this.boxH,
    required this.top,
    required this.right,
    required this.reserve,
    required this.cardAlign,
  });
  final double boxW, boxH, top, right, reserve;
  final Alignment cardAlign;
}

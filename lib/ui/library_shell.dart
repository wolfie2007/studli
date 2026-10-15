import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderSliverMultiBoxAdaptor, SliverMultiBoxAdaptorParentData;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/indexer.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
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

const _shelfMaxWidth = 840.0;

class LibraryShell extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  const LibraryShell({super.key, required this.store, required this.indexer});
  @override
  State<LibraryShell> createState() => _LibraryShellState();
}

class _LibraryShellState extends State<LibraryShell>
    with TickerProviderStateMixin, RestorationMixin {
  late final pager = AnimationController.unbounded(
    vsync: this,
    value: tab.toDouble(),
  );
  final pagerLocked = ValueNotifier(false);
  bool navDragging = false;
  bool pageDragging = false;
  final libraryNavigator = GlobalKey<NavigatorState>();
  late final _LibraryStackObserver libraryStack = _LibraryStackObserver((
    hasSubject,
    dockVisible,
  ) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final subjectId = libraryStack.subjectId;
      if (!mounted ||
          (libraryHasSubject == hasSubject &&
              libraryDockVisible == dockVisible &&
              savedSubjectId.value == subjectId)) {
        return;
      }
      setState(() {
        libraryHasSubject = hasSubject;
        libraryDockVisible = dockVisible;
        final chrome = libraryChrome[libraryStack.currentPage];
        libraryScroll = chrome?.$1;
        librarySelectionActive = chrome?.$2 ?? false;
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
  final libraryChrome = <Route<dynamic>, (ScrollController, bool)>{};
  final savedSubjectId = RestorableStringN(null);
  final savedSubjectScroll = RestorableDouble(0);
  void registerLibraryChrome(
    Route<dynamic> route,
    ScrollController? controller,
    bool selectionActive,
  ) {
    if (!mounted) return;
    if (controller == null) {
      libraryChrome.remove(route);
    } else {
      if (libraryChrome[route]?.$1 != controller) {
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
      libraryChrome[route] = (controller, selectionActive);
    }
    final chrome = libraryChrome[libraryStack.currentPage];
    if (libraryScroll != chrome?.$1 ||
        librarySelectionActive != (chrome?.$2 ?? false)) {
      setState(() {
        libraryScroll = chrome?.$1;
        librarySelectionActive = chrome?.$2 ?? false;
      });
    }
  }

  void updatePagerLock() {
    pagerLocked.value = navDragging || (tab == 0 && libraryHasSubject);
  }

  int pagerEpoch = 0;
  final pullProgress = ValueNotifier(0.0);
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
      registerForRestoration(savedScroll[i], 'tab_scroll_$i');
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
  double pull = 0;
  late int tab = (widget.store.settings['lastTab'] as int? ?? 0).clamp(0, 3);
  bool importing = false;
  bool reminding = false;
  int shareRoutes = 0;
  Future<void>? shareWork;
  // The opening host owns startup; shell is always ready to receive routes.
  final bool opening = false;
  List<IncomingFile> pending = [];
  final searchKey = GlobalKey<SearchPageState>();
  @override
  void initState() {
    super.initState();
    widget.store.addListener(changed);
    PlatformBridge.channel.setMethodCallHandler((call) async {
      if (call.method == 'shareReady') await shares();
      if (call.method == 'backupReminder') await openReminder();
      if (call.method == 'platformNotice') await platformNotice();
    });
    shares();
    platformNotice();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      widget.indexer.releaseStartup();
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
    pager.dispose();
    pagerLocked.dispose();
    pullProgress.dispose();
    for (final controller in tabScrollControllers) {
      controller.dispose();
    }
    for (final offset in savedScroll) {
      offset.dispose();
    }
    savedSubjectId.dispose();
    savedSubjectScroll.dispose();
    widget.store.removeListener(changed);
    PlatformBridge.channel.setMethodCallHandler(null);
    super.dispose();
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
      final screen = MediaQuery.sizeOf(context);
      await Navigator.push(
        context,
        ContainerRoute(
          sourceBounds: Rect.fromLTWH(
            20,
            screen.height - 96,
            screen.width - 40,
            76,
          ),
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
      );
    } finally {
      adding = false;
    }
  }

  void commit(int value) {
    if (!mounted || value < 0 || value > 3) return;
    if (tab == value) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (tab != value) setState(() => tab = value);
    updatePagerLock();
    widget.store.setSetting('lastTab', value, notify: false);
  }

  void select(int value) {
    if (!mounted || value < 0 || value > 3) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (value == tab &&
        !pager.isAnimating &&
        !navDragging &&
        !pageDragging &&
        (pager.value - value).abs() < Motion.tolerance.distance) {
      if (value == 0 && libraryHasSubject) {
        libraryNavigator.currentState?.popUntil((route) => route.isFirst);
        return;
      }
      final controller = tabScrollControllers[value];
      if (controller.positions.length == 1) {
        controller.animateTo(
          controller.position.minScrollExtent,
          duration: Motion.time(context, Motion.spatial),
          curve: Motion.easeOut,
        );
      }
      return;
    }
    setState(() {
      navDragging = false;
      pagerEpoch++;
    });
    updatePagerLock();
    commit(value);
    Motion.haptic(context);
    if (Motion.reduced(context)) {
      pager.value = value.toDouble();
    } else {
      pager.animateWith(
        Motion.simulation(pager.value, value.toDouble(), pager.velocity),
      );
    }
    if (value == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && tab == 1 && ModalRoute.of(context)?.isCurrent == true) {
          searchKey.currentState?.focusSearch();
        }
      });
    }
  }

  void beginNavDrag() {
    FocusManager.instance.primaryFocus?.unfocus();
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
    commit(target);
    if (Motion.reduced(context)) {
      pager.value = target.toDouble();
    } else {
      pager.animateWith(
        Motion.simulation(pager.value, target.toDouble(), velocity),
      );
    }
  }

  bool scroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    if (n is OverscrollNotification &&
        tab == 0 &&
        !libraryHasSubject &&
        n.overscroll < 0 &&
        n.dragDetails != null &&
        n.metrics.pixels <= n.metrics.minScrollExtent) {
      pull += -n.overscroll;
      final previous = pullProgress.value;
      pullProgress.value = (pull / Motion.pullThreshold).clamp(0, 1);
      if (previous < 1 && pullProgress.value == 1) Motion.haptic(context);
    }
    if (n is ScrollEndNotification) {
      if (pull >= Motion.pullThreshold) select(1);
      pull = 0;
      pullProgress.value = 0;
    }
    return false;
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
            onNavigate: select,
          )
        : LibraryHome(
            store: widget.store,
            indexer: widget.indexer,
            onAdd: add,
            onNavigate: select,
            pullProgress: pullProgress,
            scrollController: homeScrollController,
          ),
  );

  @override
  Widget build(BuildContext context) {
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
                    child: NotificationListener<ScrollNotification>(
                      onNotification: scroll,
                      child: MotionPager(
                        onDragging: (value) {
                          pageDragging = value;
                        },
                        externalDriving: navDragging,
                        interactionEpoch: pagerEpoch,
                        progress: pager,
                        selected: tab,
                        onSelected: commit,
                        children: [
                          _LibraryChromeScope(
                            register: registerLibraryChrome,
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
                          SearchPage(
                            key: searchKey,
                            active: tab == 1,
                            scrollController: tabScrollControllers[1],
                            store: widget.store,
                            indexer: widget.indexer,
                          ),
                          MaterialsList(
                            store: widget.store,
                            indexer: widget.indexer,
                            favorites: true,
                            scrollController: tabScrollControllers[2],
                            onAdd: add,
                            onNavigate: select,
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
                  ),
                  // The nav bar floats above the system keyboard automatically:
                  // bottom offset = current keyboard inset (animates per-frame).
                  // When keyboard is closed viewInsetsOf.bottom == 0 and
                  // SafeArea inside StudliNav adds the home-indicator gap.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: MediaQuery.viewInsetsOf(context).bottom,
                    child: StudliNav(
                      visible:
                          tab != 0 ||
                          (libraryDockVisible && !librarySelectionActive),
                      selected: tab,
                      onSelected: select,
                      scrollController: tab == 0
                          ? libraryScroll ?? homeScrollController
                          : tabScrollControllers[tab],
                      searchBadge: widget.indexer.jobs.isNotEmpty,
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
  final void Function(Route<dynamic>, ScrollController?, bool) register;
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
          body: EmptyState(
            title: 'Subject could not load.',
            body: readableError(snapshot.error!),
            action: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to Library'),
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
          body: EmptyState(
            title: 'This subject is no longer here.',
            body: 'Return to your Library to choose another subject.',
            action: TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Back to Library'),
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

Future<void> addMaterial(
  BuildContext context,
  LibraryStore store,
  LibraryIndexer indexer, {
  String? subjectId,
}) async {
  final subjects = await store.subjects();
  if (!context.mounted) return;
  final destination = subjects.where((s) => s.id == subjectId).firstOrNull;
  final choice = await sheet<String>(
    context,
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        sheetHeader(context, 'Add material'),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              destination == null
                  ? 'Choose a home before saving'
                  : 'To ${destination.name}',
            ),
          ),
        ),
        for (final entry in [
          ('pdf', Sketch.pdf, 'Import PDFs', 'Choose one or many files'),
          (
            'image',
            Sketch.image,
            'Photos & screenshots',
            'Select images from your phone',
          ),
          (
            'note',
            Sketch.note,
            'Write a note',
            'Text, checklists and attachments',
          ),
          (
            'folder',
            Sketch.folder,
            'Import a folder',
            'Bring a whole collection',
          ),
        ])
          StaggerIn(
            index: const {
              'pdf': 0,
              'image': 1,
              'note': 2,
              'folder': 3,
            }[entry.$1]!,
            child: Builder(
              builder: (rowContext) => PressScale(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 10,
                  ),
                  leading: SketchIcon(entry.$2),
                  title: Text(entry.$3),
                  subtitle: Text(entry.$4),
                  trailing: const SketchIcon(Sketch.arrow, size: 20),
                  onTap: () {
                    if (entry.$1 == 'note') {
                      final box = rowContext.findRenderObject() as RenderBox;
                      Navigator.of(rowContext).pushReplacement(
                        ContainerRoute(
                          sourceBounds:
                              box.localToGlobal(Offset.zero) & box.size,
                          builder: (_) => NoteEditorPage(
                            store: store,
                            subjectId: subjectId,
                          ),
                        ),
                      );
                    } else {
                      Navigator.pop(rowContext, entry.$1);
                    }
                  },
                ),
              ),
            ),
          ),
        const SizedBox(height: 24),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'note') {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditorPage(store: store, subjectId: subjectId),
      ),
    );
    return;
  }
  try {
    final files = choice == 'folder'
        ? await PlatformBridge.pickFolder()
        : await PlatformBridge.pick(images: choice == 'image');
    if (files.isNotEmpty && context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImportPage(
            store: store,
            files: files,
            subjectId: subjectId,
            onSaved: indexer.kick,
            indexer: indexer,
          ),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) feedback(context, readableError(e));
  }
}

class LibraryHome extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  final Future<void> Function({String? subjectId}) onAdd;
  final ValueChanged<int>? onNavigate;
  final ValueNotifier<double>? pullProgress;
  final ScrollController? scrollController;
  const LibraryHome({
    super.key,
    required this.store,
    required this.indexer,
    required this.onAdd,
    this.onNavigate,
    this.pullProgress,
    this.scrollController,
  });
  @override
  State<LibraryHome> createState() => _LibraryHomeState();
}

class _LibraryHomeState extends State<LibraryHome>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const _dropSettle = Duration(milliseconds: 250);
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
        Motion.haptic(context);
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
    Motion.haptic(context);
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
    final box = bookKeys[subject.id]?.currentContext?.findRenderObject();
    final overlay = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    if (box is! RenderBox || overlay is! RenderBox) return;
    final bounds = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    final action = await showMenu<String>(
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromRect(bounds, Offset.zero & overlay.size),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      popUpAnimationStyle: AnimationStyle(
        duration: Motion.time(context, Motion.base),
        reverseDuration: Motion.time(context, Motion.exit),
        curve: Motion.easeOut,
      ),
      items: const [
        PopupMenuItem(value: 'open', child: Text('Open subject')),
        PopupMenuItem(value: 'rename', child: Text('Rename')),
        PopupMenuItem(value: 'add', child: Text('Add material')),
        PopupMenuItem(value: 'manage', child: Text('Delete subject')),
      ],
    );
    if (!mounted) return;
    switch (action) {
      case 'open':
        await open(context, subject);
      case 'rename':
        await editSubject(context, store, subject: subject);
      case 'add':
        await onAdd(subjectId: subject.id);
      case 'manage':
        await manageSubject(context, store, subject);
    }
  }

  Future<void> open(BuildContext context, Subject s) async {
    if (openingSubject || !mounted) return;
    openingSubject = true;
    FocusManager.instance.primaryFocus?.unfocus();
    final render = bookKeys[s.id]?.currentContext?.findRenderObject();
    final source = render is RenderBox && render.hasSize
        ? render.localToGlobal(Offset.zero) & render.size
        : const Rect.fromLTWH(24, 120, 320, 72);
    try {
      await Navigator.push(
        context,
        ContainerRoute(
          sourceBounds: source,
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
          Motion.haptic(context, kind: HapticKind.medium);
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
          if (shouldOpen) restoreCup(_dropSettle);
          Motion.haptic(context, kind: HapticKind.heavy);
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
        padding: EdgeInsets.only(
          bottom: 112 + MediaQuery.paddingOf(context).bottom,
        ),
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeading(
              'Library',
              leading: const HeaderMonogram(),
              subtitle: subjects.isEmpty
                  ? 'A little room for your material'
                  : '${countLabel(subjects.length, 'subject')} · ${countLabel(subjects.fold<int>(0, (n, s) => n + s.count), 'item')}',
              trailing: SketchButton(
                Sketch.add,
                label: 'Create subject',
                onPressed: () => editSubject(context, store),
              ),
            ),
            PullReveal(
              progress: widget.pullProgress,
              child: SearchEntry(
                'Search everything',
                onTap: () => onNavigate?.call(1),
              ),
            ),
            if (snapshot.hasError)
              EmptyState(
                title: 'Your shelf needs another try.',
                body: readableError(snapshot.error!),
              )
            else if (!snapshot.hasData)
              const Padding(padding: EdgeInsets.all(24), child: DelayedLoader())
            else if (subjects.isEmpty) ...[
              EmptyState(
                title: 'Your first subject starts here.',
                body:
                    'Make a home for the PDFs, screenshots and notes you keep.',
                action: PressScale(
                  child: FilledButton(
                    onPressed: () => editSubject(context, store),
                    child: const Text('Create my first subject'),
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
                                onOpen: (s) => open(context, s),
                              ),
                            ),
                          ),
                          child: Text(
                            'View all ${countLabel(subjects.length, 'subject')}',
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
  Future<void> bookActions(BuildContext context, Subject subject) async {
    final action = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: SubjectBook(subject: subject),
          ),
          for (final e in [
            ('open', Sketch.book, 'Open subject'),
            ('rename', Sketch.edit, 'Rename'),
            ('add', Sketch.add, 'Add material'),
            ('manage', Sketch.trash, 'Delete subject'),
          ])
            PressScale(
              child: ListTile(
                leading: SketchIcon(e.$2),
                title: Text(e.$3),
                onTap: () => Navigator.pop(context, e.$1),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'open':
        open(context, subject);
      case 'rename':
        await editSubject(context, store, subject: subject);
      case 'add':
        await onAdd(subjectId: subject.id);
      case 'manage':
        await manageSubject(context, store, subject);
    }
  }
}

class AllSubjectsPage extends StatefulWidget {
  final LibraryStore store;
  final ValueChanged<Subject> onOpen;
  const AllSubjectsPage({super.key, required this.store, required this.onOpen});
  @override
  State<AllSubjectsPage> createState() => _AllSubjectsPageState();
}

class _AllSubjectsPageState extends State<AllSubjectsPage> {
  String query = '';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('All subjects')),
    body: ListView(
      children: [
        const PageHeading('Your whole shelf.'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Find a subject',
              prefixIcon: Center(child: AppIcon(AppIcons.search, size: 20)),
              prefixIconConstraints: BoxConstraints(
                minWidth: 40,
                minHeight: 40,
              ),
            ),
            onChanged: (v) => setState(() => query = v),
          ),
        ),
        FutureBuilder<List<Subject>>(
          future: widget.store.subjects(),
          builder: (context, snapshot) => Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                for (final s in (snapshot.data ?? []).where(
                  (s) => normalize(s.name).contains(normalize(query)),
                ))
                  SubjectBook(
                    subject: s,
                    compact: true,
                    onTap: () => widget.onOpen(s),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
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
                child: const Text('Add material'),
              ),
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
    duration: Motion.time(context, const Duration(milliseconds: 360)),
    curve: Curves.linear,
    child: child,
    builder: (context, value, child) {
      final opacity = 1 - (value / .39).clamp(0.0, 1.0);
      final collapse = ((value - .39) / .61).clamp(0.0, 1.0);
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
    if (reportedSelection == selecting) return;
    reportedSelection = selecting;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) scope.register(route, controller, selecting);
    });
  }

  late Future<List<MaterialItem>> materialsFuture = loadMaterials();
  Future<List<MaterialItem>> loadMaterials() => widget.store.materials(
    subjectId: widget.subject?.id,
    favorites: widget.favorites,
    type: type,
    sort: sort,
    limit: limit,
  );
  final collapse = ValueNotifier(0.0);
  final coverPull = ValueNotifier(0.0);
  final appeared = <String>{};
  final removingFavorites = <String>{};
  late Subject? currentSubject = widget.subject;
  String? type;
  late String sort =
      widget.store.settings['sort:${widget.subject?.id}'] as String? ?? 'added';
  int limit = 60;
  final selected = <String>{};
  String favoritesQuery = '';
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

  void indexingProgress() {
    if (!mounted) return;
    materialsFuture.then((list) {
      if (!mounted) return;
      if (list.any((m) => m.state == 'indexing' || m.state == 'queued')) {
        setState(() {
          materialsFuture = loadMaterials();
        });
      }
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
    coverPull.dispose();
    if (subjectScroll != widget.scrollController) subjectScroll?.dispose();
    final scope = chrome;
    final route = chromeRoute;
    if (scope != null && route != null && subjectScroll != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        scope.register(route, null, false);
      });
    }
    widget.store.subjectsNotifier.removeListener(changed);
    widget.indexer.progressNotifier.removeListener(indexingProgress);
    super.dispose();
  }

  Future<void> removeFavorite(MaterialItem item) async {
    if (!removingFavorites.add(item.id)) return;
    setState(() {});
    await Future<void>.delayed(const Duration(milliseconds: 360));
    if (!mounted) return;
    await toggleFavoriteWithUndo(context, widget.store, item);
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

  Future<void> sorting() async {
    await sheet(
      context,
      StatefulBuilder(
        builder: (context, set) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            sheetHeader(context, 'Sort and filter'),
            for (final e in [
              ('added', 'Recently added'),
              ('title', 'Name A to Z'),
              ('size', 'File size'),
              ('type', 'File type'),
            ])
              PressScale(
                child: ListTile(
                  title: Text(e.$2),
                  trailing: sort == e.$1
                      ? const SketchIcon(Sketch.check)
                      : null,
                  onTap: () => set(() => sort = e.$1),
                ),
              ),
            TypeFilters(value: type, onChanged: (v) => set(() => type = v)),
            Padding(
              padding: const EdgeInsets.all(24),
              child: PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Apply'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await widget.store.setSetting('sort:${widget.subject?.id}', sort);
    if (mounted) {
      setState(() {
        materialsFuture = loadMaterials();
      });
    }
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
                    'Move ${countLabel(ids.length, 'file')}',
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
                      child: const Text('Move files'),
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
            title: Text('Delete ${countLabel(ids.length, 'file')}?'),
            content: const Text(
              'This removes their Studli copies. The originals are untouched.',
            ),
            actions: [
              PressScale(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep files'),
                ),
              ),
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete files'),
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
            '${countLabel(ids.length, 'file')} deleted.',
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

  @override
  Widget build(BuildContext context) {
    reportChrome();
    final body = FutureBuilder<List<MaterialItem>>(
      future: materialsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasData) restoreScrollAfterLoad();
        final items = (snapshot.data ?? [])
            .where(
              (m) => normalize(m.title).contains(normalize(favoritesQuery)),
            )
            .toList();
        if (widget.favorites) {
          final order = {
            for (final (index, item) in items.indexed) item.id: index,
          };
          items.sort((a, b) {
            final name = a.subjectName.compareTo(b.subjectName);
            if (name != 0) return name;
            final subject = a.subjectId.compareTo(b.subjectId);
            return subject != 0
                ? subject
                : order[a.id]!.compareTo(order[b.id]!);
          });
        }
        return ListView(
          controller: subjectScroll ?? widget.scrollController,
          // Platform-adaptive: Android clamps, iOS bounces. The cover-pull
          // animation listens to OverscrollNotification, which both emit, so
          // the custom affordance survives the platform default.
          physics: AlwaysScrollableScrollPhysics(
            parent: ScrollConfiguration.of(context).getScrollPhysics(context),
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(
            bottom: widget.subject != null
                ? (widget.onNavigate == null ? 24 : 112)
                : 112 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            ValueListenableBuilder<double>(
              valueListenable: coverPull,
              builder: (context, overscroll, _) => AnimatedScale(
                duration: Motion.time(context, Motion.base),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                scale: 1 + (overscroll / 600).clamp(0.0, .25),
                child: PageHeading(
                  selected.isNotEmpty
                      ? '${selected.length} selected'
                      : widget.favorites
                      ? 'Favorites'
                      : currentSubject?.name ?? 'Materials',
                  subtitle: widget.favorites
                      ? '${items.length} saved for quick access'
                      : '${countLabel(currentSubject?.count ?? 0, 'item')}${(currentSubject?.noteCount ?? 0) > 0 ? ' · ${countLabel(currentSubject!.noteCount, 'note')}' : ''}',
                  trailing: widget.favorites
                      ? null
                      : SketchButton(
                          Sketch.add,
                          label: 'Add material',
                          onPressed: () =>
                              widget.onAdd(subjectId: widget.subject?.id),
                        ),
                ),
              ),
            ),
            if (widget.favorites)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search favorites',
                  ),
                  onChanged: (v) => setState(() => favoritesQuery = v),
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
              const Padding(
                padding: EdgeInsets.all(24),
                child: DelayedLoader(),
              ),
            if (snapshot.hasData) ...[
              for (final (index, item) in items.indexed) ...[
                if (widget.favorites &&
                    (index == 0 ||
                        items[index - 1].subjectId != item.subjectId))
                  SectionLabel(
                    item.subjectName,
                    key: ValueKey('heading:${item.subjectId}'),
                  ),
                StaggerIn(
                  key: ValueKey(item.id),
                  index: index,
                  delay: const Duration(milliseconds: 24),
                  maxDelay: const Duration(milliseconds: 120),
                  travel: 16,
                  animate: appeared.add(item.id),
                  child: _FavoriteExit(
                    removing: removingFavorites.contains(item.id),
                    child: MaterialRow(
                      key: ValueKey(item.id),
                      item: item,
                      onOpenFrom: (rect) => Navigator.push(
                        context,
                        ContainerRoute(
                          sourceBounds: rect,
                          builder: (_) => ReaderPage(
                            store: widget.store,
                            indexer: widget.indexer,
                            item: item,
                          ),
                        ),
                      ),
                      swipeEnabled: widget.subject != null,
                      onMove: () => materialActions(
                        context,
                        widget.store,
                        widget.indexer,
                        item,
                        initialChoice: 'move',
                      ),
                      onDelete: () => materialActions(
                        context,
                        widget.store,
                        widget.indexer,
                        item,
                        initialChoice: 'delete',
                      ),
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
                        Motion.haptic(context);
                        setState(
                          () => selected.contains(item.id)
                              ? selected.remove(item.id)
                              : selected.add(item.id),
                        );
                      },
                      onOpen: () => selected.isNotEmpty
                          ? setState(
                              () => selected.contains(item.id)
                                  ? selected.remove(item.id)
                                  : selected.add(item.id),
                            )
                          : Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ReaderPage(
                                  store: widget.store,
                                  indexer: widget.indexer,
                                  item: item,
                                ),
                              ),
                            ),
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
              if (items.isEmpty)
                widget.favorites
                    ? EmptyState(
                        key: const ValueKey('materials-empty'),
                        title: 'Keep the useful ones close.',
                        body:
                            'Star a file whenever you want to find it quickly again.',
                        icon: Sketch.heart,
                        action: PressScale(
                          child: FilledButton(
                            onPressed: () => widget.onNavigate?.call(0),
                            child: const Text('Browse my library'),
                          ),
                        ),
                      )
                    : _SubjectEmptyState(
                        key: const ValueKey('materials-empty'),
                        type: type,
                        onAdd: () =>
                            widget.onAdd(subjectId: widget.subject?.id),
                      ),
            ],
            if (items.length == limit)
              PressScale(
                child: TextButton(
                  onPressed: () => setState(() {
                    limit += 60;
                    materialsFuture = loadMaterials();
                  }),
                  child: const Text('Show more files'),
                ),
              ),
          ],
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
          title: ValueListenableBuilder<double>(
            valueListenable: collapse,
            builder: (context, t, _) => Stack(
              alignment: Alignment.center,
              children: [
                Opacity(opacity: 1 - t, child: const Text('Subject')),
                Opacity(
                  opacity: t,
                  child: Text(
                    currentSubject!.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          leading: SketchButton(
            Sketch.back,
            label: 'Back',
            onPressed: () {
              if (selected.isNotEmpty) {
                setState(() => selected.clear());
              } else {
                Navigator.pop(context);
              }
            },
          ),
          actions: [
            SketchButton(
              Sketch.reorder,
              label: 'Sort and filter',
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
              label: 'Add material',
              onPressed: () => widget.onAdd(subjectId: currentSubject!.id),
            ),
          ],
        ),
        body: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.axis == Axis.vertical && n.depth == 0) {
              collapse.value = (n.metrics.pixels / 120).clamp(0, 1);
              if (n is OverscrollNotification && n.overscroll < 0) {
                coverPull.value = (coverPull.value - n.overscroll).clamp(
                  0,
                  150,
                );
              } else if (n is ScrollEndNotification || n.metrics.pixels > 0) {
                coverPull.value = 0;
              }
            }
            return false;
          },
          child: body,
        ),
        bottomNavigationBar: selected.isNotEmpty
            ? SafeArea(
                child: Center(
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(32),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? .35
                                    : .12,
                              ),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                              spreadRadius: -2,
                            ),
                          ],
                        ),
                        child: GlassContainer(
                          useOwnLayer: true,
                          shape: const LiquidRoundedSuperellipse(
                            borderRadius: 32,
                          ),
                          settings: LiquidGlassSettings(
                            thickness: 26,
                            blur: 4,
                            refractiveIndex: 1.25,
                            chromaticAberration: 0.28,
                            glassColor: Theme.of(context).colorScheme.surface
                                .withValues(
                                  alpha:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? .82
                                      : .90,
                                ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                PressScale(
                                  child: TextButton.icon(
                                    onPressed: () => bulk('move'),
                                    icon: const SketchIcon(Sketch.move),
                                    label: const Text('Move'),
                                  ),
                                ),
                                PressScale(
                                  child: TextButton.icon(
                                    onPressed: () => bulk('star'),
                                    icon: const SketchIcon(Sketch.heart),
                                    label: const Text('Star'),
                                  ),
                                ),
                                PressScale(
                                  child: TextButton.icon(
                                    onPressed: () => bulk('delete'),
                                    icon: const SketchIcon(Sketch.trash),
                                    label: const Text('Delete'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : widget.onNavigate == null
            ? StudliNav(selected: 0, onSelected: navigate)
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

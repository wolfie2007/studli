import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import '../core/reader_preview.dart';
import 'package:flutter/material.dart' hide DataRow;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import '../core/library_store.dart';
import '../core/app_failure.dart';
import '../core/models.dart';
import '../core/indexer.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'import_page.dart';
import 'note_editor.dart';
import 'subject_forms.dart';
import 'search_page.dart';
import 'motion_image_viewer.dart';
import 'pdf_reader_controls.dart';
import 'pdf_reader_search.dart';
import '../services/widget_sync.dart';

class _PasswordDialog extends StatefulWidget {
  final bool retry;
  const _PasswordDialog({required this.retry});
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final input = TextEditingController();
  bool obscure = true;
  @override
  void dispose() {
    input.clear();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('PDF password'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Nudge(
          error: widget.retry ? true : null,
          child: TextField(
            controller: input,
            autofocus: true,
            obscureText: obscure,
            onSubmitted: (value) => Navigator.pop(context, value),
            decoration: InputDecoration(
              labelText: 'PDF password',
              errorMaxLines: 4,
              errorText: widget.retry ? 'Incorrect password; try again.' : null,
              suffixIcon: AppIconButton(
                icon: obscure ? AppIcons.eye : AppIcons.eyeOff,
                size: 20,
                semanticLabel: obscure ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => obscure = !obscure),
              ),
              suffixIconConstraints: const BoxConstraints(
                minWidth: 48,
                minHeight: 48,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text('Your password stays on this phone and is not saved.'),
      ],
    ),
    actions: [
      PressScale(
        child: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ),
      PressScale(
        child: FilledButton(
          onPressed: () => Navigator.pop(context, input.text),
          child: const Text('Open PDF'),
        ),
      ),
    ],
  );
}

class _PaperSkeleton extends StatefulWidget {
  const _PaperSkeleton();
  @override
  State<_PaperSkeleton> createState() => _PaperSkeletonState();
}

class _PaperSkeletonState extends State<_PaperSkeleton>
    with SingleTickerProviderStateMixin {
  late final breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context) || MotionScope.liteOf(context)) {
      breath.value = 1;
      breath.stop();
    } else if (!breath.isAnimating) {
      breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: .72,
      child: Container(
        margin: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: FadeTransition(
            opacity: Tween<double>(begin: .24, end: .54).animate(breath),
            child: const SketchIcon(Sketch.pdf, size: 28),
          ),
        ),
      ),
    ),
  );
}

class ReaderPage extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  final MaterialItem item;
  final int? matchPage;
  final String? matchQuery;
  const ReaderPage({
    super.key,
    required this.store,
    required this.indexer,
    required this.item,
    this.matchPage,
    this.matchQuery,
  });
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  PdfViewerController pdf = PdfViewerController();
  PdfDocumentRefFile? pdfReference;
  PdfTextSearcher? searcher;
  final find = TextEditingController();
  final imageTransform = TransformationController();
  late MaterialItem item = widget.item;
  late int page = widget.matchPage ?? item.page;
  int _opened = DateTime.now().millisecondsSinceEpoch;
  late int _queuedPage = widget.item.page;
  Future<void> _pageWrite = Future.value();
  int _writeRevision = 0;
  int total = 0;
  bool showFind = false, missing = false, checking = true;
  bool pdfMounted = false, pdfReady = false;
  Animation<double>? _routeAnimation;
  Timer? debounce;
  Timer? findDebounce;
  Timer? indexSearchDebounce;
  ReaderSearchMatch? preferredSearchMatch;
  final findFocus = FocusNode();
  bool finding = false, indexedFindPending = false, nativeFindPending = false;
  String activeQuery = '', nativeQuery = '', bookmarkSnapshot = '';
  String? findError;
  int activeMatch = -1;
  Future<void> bookmarkWrites = Future<void>.value();
  int passwordAttempts = 0;

  /// Why the document could not be opened (L4/C4). A locked file, a damaged
  /// file and a file that is gone are different problems and must not share
  /// one message.
  FailureKind? failure;

  /// The password prompt was dismissed rather than answered.
  bool passwordCancelled = false;

  /// Bumped to rebuild the viewer from scratch (a fresh document reference
  /// asks the engine for the password again).
  int pdfEpoch = 0;
  ui.Image? _openingImage;
  PreviewKey get _previewKey =>
      (boundGeneration!, item.id, item.fileId ?? '', item.hash, page);

  void _loadOpeningImage() {
    _openingImage?.dispose();
    _openingImage = item.type == 'pdf'
        ? widget.store.readerPreview.read(_previewKey)
        : null;
  }

  void _queuePreview() {
    if (pdfReady &&
        pdf.isReady &&
        passwordAttempts == 0 &&
        !deleted &&
        !missing) {
      widget.store.readerPreview.schedule(this, _previewKey, pdf.document);
    }
  }

  int findEpoch = 0;
  bool _findSuspended = false;
  IndexingCancellation _readerIndexCancellation = IndexingCancellation();

  void _cancelReaderIndexing() {
    _readerIndexCancellation.cancel();
    _readerIndexCancellation = IndexingCancellation();
  }

  String? boundItemId;
  String? boundGeneration;
  bool deleted = false;
  bool horizontalPages = false;
  bool chromeVisible = true;
  final dockKey = GlobalKey();
  double dockHeight = 0;
  double get pdfTopInset =>
      MediaQuery.paddingOf(context).top +
      (MediaQuery.textScalerOf(context).scale(15) * 2.7 + 12).clamp(
        56.0,
        140.0,
      );
  double get pdfBottomInset =>
      MediaQuery.viewPaddingOf(context).bottom +
      (MediaQuery.textScalerOf(context).scale(13) > 16 ? 148 : 84);
  void measureDock() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = dockKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) {
        if (dockHeight != 0) setState(() => dockHeight = 0);
        return;
      }
      if (box.size.height != dockHeight) {
        setState(() => dockHeight = box.size.height);
      }
    });
  }

  late final viewport = AnimationController.unbounded(vsync: this);
  Matrix4? viewportFrom, viewportTo;
  bool viewportPdf = false;
  int pdfGesturePage = 1, pdfGestureEpoch = 0;
  Offset pdfGestureOrigin = Offset.zero, pdfGestureDelta = Offset.zero;
  bool pdfGestureFit = false, pdfGesturePinch = false, pdfGestureEdge = false;
  double fitZoom(int number) =>
      pdf.calcMatrixForFit(pageNumber: number)?.getMaxScaleOnAxis() ??
      pdf.minScale;
  void pdfStart(ScaleStartDetails details) {
    stopPdfMotion();
    readingInteraction();
    pdfGestureEpoch++;
    pdfGesturePage = page;
    pdfGestureOrigin = details.focalPoint;
    pdfGestureDelta = Offset.zero;
    pdfGesturePinch = details.pointerCount > 1;
    pdfGestureEdge =
        details.focalPoint.dx < Motion.edge ||
        details.focalPoint.dx > MediaQuery.sizeOf(context).width - Motion.edge;
    pdfGestureFit =
        pdf.isReady &&
        pdf.currentZoom <= fitZoom(page) * (1 + Motion.fitTolerance);
  }

  void pdfUpdate(ScaleUpdateDetails details) {
    pdfGesturePinch |= details.pointerCount > 1;
    pdfGestureDelta = details.focalPoint - pdfGestureOrigin;
  }

  void pdfEnd(ScaleEndDetails details) {
    if (!horizontalPages ||
        !pdfGestureFit ||
        pdfGesturePinch ||
        pdfGestureEdge ||
        !pdf.isReady ||
        pdf.currentZoom > fitZoom(pdfGesturePage) * (1 + Motion.fitTolerance) ||
        pdfGestureDelta.dx.abs() < Motion.intent ||
        pdfGestureDelta.dy.abs() > pdfGestureDelta.dx.abs() * Motion.angle) {
      return;
    }
    final velocity = details.velocity.pixelsPerSecond.dx;
    final projected = pdfGestureDelta.dx + velocity * Motion.projection;
    final commit =
        velocity.abs() >= Motion.flick ||
        projected.abs() >= pdf.viewSize.width * Motion.pageCommit;
    final target = (pdfGesturePage + (commit ? -projected.sign.toInt() : 0))
        .clamp(1, total);
    final token = pdfGestureEpoch;
    // pdfrx starts inertia after onInteractionEnd returns. Stop it in the
    // following microtask, before another frame, without a second recognizer.
    scheduleMicrotask(() {
      if (!mounted || token != pdfGestureEpoch || !pdf.isReady) return;
      pdf.stopInteractiveViewerAnimation();
      final matrix = pdf.calcMatrixForFit(pageNumber: target);
      if (matrix == null) return;
      final distance = matrix.storage[12] - pdf.value.storage[12];
      animateViewport(
        matrix,
        document: true,
        velocity: distance.abs() < 1 ? 0 : velocity / distance,
      );
    });
  }

  void animateViewport(
    Matrix4 target, {
    bool document = false,
    double velocity = 0,
  }) {
    if (document) {
      stopPdfMotion();
      if (!pdf.isReady) return;
    } else {
      viewport.stop();
    }
    viewportPdf = document;
    viewportFrom = (document ? pdf.value : imageTransform.value).clone();
    viewportTo = target;
    if (Motion.reduced(context)) {
      document ? pdf.value = target : imageTransform.value = target;
      return;
    }
    viewport.value = 0;
    viewport.animateWith(Motion.simulation(0, 1, velocity, Motion.smooth));
  }

  void viewportTick() {
    if (viewportFrom == null || viewportTo == null) return;
    final value = Matrix4Tween(
      begin: viewportFrom,
      end: viewportTo,
    ).lerp(viewport.value);
    if (viewportPdf) {
      if (pdf.isReady) pdf.value = value;
    } else {
      imageTransform.value = value;
    }
  }

  void toggleChrome() {
    if (MediaQuery.accessibleNavigationOf(context)) return;
    setState(() => chromeVisible = !chromeVisible);
  }

  void stopPdfMotion() {
    viewport.stop();
    pdfGestureEpoch++;
    if (pdf.isReady) {
      // A zero-duration navigation resets pdfrx's navigation controller too;
      // stopping InteractiveViewer inertia alone does not cancel that writer.
      unawaited(pdf.goTo(pdf.value.clone(), duration: Duration.zero));
    }
  }

  void goToPage(int number) {
    if (!pdf.isReady || total == 0) return;
    final target = number.clamp(1, total);
    final matrix = pdf.calcMatrixForFit(pageNumber: target);
    if (matrix != null) animateViewport(matrix, document: true);
  }

  void fitPage() => goToPage(page);

  void changeLayout() {
    if (!pdf.isReady) return;
    stopPdfMotion();
    final target = page;
    setState(() => horizontalPages = !horizontalPages);
    pdf.invalidate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && pdf.isReady) goToPage(target);
    });
  }

  void readingInteraction() {
    viewport.stop();
    if (chromeVisible &&
        !showFind &&
        !MediaQuery.accessibleNavigationOf(context)) {
      setState(() => chromeVisible = false);
    }
  }

  List<DataRow> indexedMatches = [];
  List<ReaderSearchMatch> searchMatches = [];
  List<int> get bookmarks =>
      (widget.store.settings['bookmarks:${item.id}'] as List? ?? [])
          .whereType<int>()
          .where((n) => n > 0 && (total == 0 || n <= total))
          .toList()
        ..sort();
  Future<void> bookmark() {
    final id = item.id, number = page;
    bookmarkWrites = bookmarkWrites
        .then((_) async {
          final pages = (widget.store.settings['bookmarks:$id'] as List? ?? [])
              .whereType<int>()
              .toSet();
          pages.contains(number) ? pages.remove(number) : pages.add(number);
          await widget.store.setSetting(
            'bookmarks:$id',
            pages.toList()..sort(),
          );
        })
        .catchError((Object error) {
          if (mounted) feedback(context, readableError(error));
        });
    return bookmarkWrites;
  }

  List<ReaderSearchMatch> get matches => searchMatches;
  void rebuildMatches() {
    searchMatches = readerSearchMatches(
      searcher?.matches.map((m) => m.pageNumber) ?? const <int>[],
      indexedMatches.map((r) => r['page'] as int),
    );
  }

  bool get hasMatches =>
      !finding && activeQuery == find.text.trim() && matches.isNotEmpty;
  String get matchPosition => finding
      ? 'Searching…'
      : findError ??
            (matches.isEmpty
                ? 'No matches'
                : '${activeMatch < 0 ? 0 : activeMatch + 1} / ${countLabel(matches.length, 'match')}');

  void nextMatch(int delta) {
    if (!hasMatches) return;
    findFocus.unfocus();
    selectMatch((activeMatch + delta) % matches.length);
  }

  void selectMatch(int index) {
    final results = matches;
    if (!pdf.isReady || index < 0 || index >= results.length) return;
    final match = results[index];
    setState(() => activeMatch = index);
    final nativeIndex = match.nativeIndex;
    if (nativeIndex == null) {
      goToPage(match.page);
    } else {
      final native = searcher!.matches[nativeIndex];
      // The same spring owns page, zoom and search navigation. The searcher
      // only finds ranges; it never launches a second viewport animation.
      final rect = pdf.calcRectForRectInsidePage(
        pageNumber: match.page,
        rect: native.bounds,
      );
      final scale = pdf.currentZoom;
      final view = pdf.viewSize;
      final bottom =
          view.height -
          MediaQuery.viewInsetsOf(context).bottom -
          (dockHeight - pdfBottomInset).clamp(0.0, view.height);
      final targetY = bottom.clamp(0.0, view.height) / 2;
      final target = pdf.calcMatrixFor(rect.center, zoom: scale);
      target.storage[13] += targetY - view.height / 2;
      animateViewport(target, document: true);
    }
    pdf.invalidate();
  }

  void searchUpdated() {
    if (!mounted || _findSuspended || activeQuery != find.text.trim()) return;
    rebuildMatches();
    if (!(searcher?.isSearching ?? false)) nativeFindPending = false;
    setState(() {});
    finishFind();
  }

  void finishFind() {
    if (!mounted || indexedFindPending || nativeFindPending) return;
    setState(() => finding = false);
    if (activeMatch < 0 && hasMatches) {
      final previous = preferredSearchMatch;
      preferredSearchMatch = null;
      final retained = previous == null
          ? -1
          : matches.indexWhere(
              (m) =>
                  m.page == previous.page &&
                  m.nativeIndex == previous.nativeIndex,
            );
      final nearest = matches.indexWhere((m) => m.page >= page);
      if (retained >= 0) {
        setState(() => activeMatch = retained);
        pdf.invalidate();
        return;
      }
      selectMatch(nearest < 0 ? 0 : nearest);
    }
  }

  void scheduleFind() {
    stopPdfMotion();
    findDebounce?.cancel();
    indexSearchDebounce?.cancel();
    indexSearchDebounce = null;
    nativeQuery = '';
    findEpoch++;
    activeQuery = find.text.trim();
    indexedMatches = [];
    searchMatches = [];
    activeMatch = -1;
    findError = null;
    searcher?.resetTextSearch();
    setState(() => finding = activeQuery.isNotEmpty);
    findDebounce = Timer(const Duration(milliseconds: 250), runFind);
  }

  void toggleFind() {
    if (showFind) {
      stopPdfMotion();
      findDebounce?.cancel();
      indexSearchDebounce?.cancel();
      indexSearchDebounce = null;
      nativeQuery = '';
      findEpoch++;
      activeQuery = '';
      find.clear();
      searcher?.resetTextSearch();
      findFocus.unfocus();
      setState(() {
        showFind = false;
        finding = false;
        indexedFindPending = false;
        indexedMatches = [];
        searchMatches = [];
        activeMatch = -1;
      });
    } else {
      setState(() {
        showFind = true;
        chromeVisible = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && showFind) {
          findFocus.requestFocus();
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _findSuspended =
        lifecycle != null && lifecycle != AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    boundItemId = item.id;
    boundGeneration = widget.store.generation.path;
    _loadOpeningImage();
    widget.store.addListener(storageChanged);
    widget.store.itemNotifier(boundItemId!).addListener(refresh);
    bookmarkSnapshot = bookmarks.join(',');
    viewport.addListener(viewportTick);
    find.text = widget.matchQuery ?? '';
    widget.store.updateItem(item.id, {'opened': _opened});
    widget.store.setSetting('resumeItem', item.id);
    // The Library offers to continue from here (X5). Unlike the launch
    // pointer, this one stays until the reader's card is dismissed.
    widget.store.setSetting('continueItem', item.id);
    check();
    // Mount the native PDF engine only after the route has finished its
    // arrival animation. Starting pdfrx on the first pushed frame parsed on the
    // same thread that drives the page transition and dropped frames; the paper
    // skeleton covers the short wait instead.
    WidgetsBinding.instance.addPostFrameCallback((_) => _schedulePdfMount());
  }

  void _schedulePdfMount() {
    if (!mounted || pdfMounted || item.type != 'pdf') return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      _mountPdf();
      return;
    }
    _routeAnimation = animation..addStatusListener(_routeStatus);
  }

  void _routeStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _mountPdf();
    if (status == AnimationStatus.dismissed) _detachRoute();
  }

  void _mountPdf() {
    _detachRoute();
    if (mounted && !pdfMounted) setState(() => pdfMounted = true);
  }

  void _detachRoute() {
    _routeAnimation?.removeStatusListener(_routeStatus);
    _routeAnimation = null;
  }

  Future<void> check() async {
    final current = item;
    final epoch = pdfEpoch;
    final exists =
        current.type == 'note' ||
        current.fileId != null &&
            await widget.store.fileFor(current.fileId!).exists();
    if (mounted && item.id == current.id && epoch == pdfEpoch) {
      setState(() {
        missing = !exists;
        checking = false;
      });
    }
  }

  Future<void> refresh() async {
    final id = boundItemId;
    if (id == null) return;
    final next = await widget.store.item(id);
    if (!mounted || boundItemId != id) return;
    if (next == null || next.data['deletedUntil'] != null) {
      setState(() {
        deleted = true;
        missing = true;
        checking = false;
      });
      findEpoch++;
      return;
    }
    bindMaterial(next);
  }

  void storageChanged() {
    if (boundGeneration != widget.store.generation.path) {
      unawaited(refresh());
    } else if (bookmarkSnapshot != bookmarks.join(',')) {
      setState(() => bookmarkSnapshot = bookmarks.join(','));
    }
  }

  void bindMaterial(MaterialItem next, {bool replacement = false}) {
    final indexChanged =
        item.indexed != next.indexed || item.state != next.state;
    final identityChanged = boundItemId != next.id;
    final documentChanged =
        replacement ||
        identityChanged ||
        item.fileId != next.fileId ||
        item.hash != next.hash ||
        boundGeneration != widget.store.generation.path;
    if (documentChanged) {
      widget.store.readerPreview.cancel(this);
      _cancelReaderIndexing();
      stopPdfMotion();
      findDebounce?.cancel();
      indexSearchDebounce?.cancel();
    }
    if (identityChanged) {
      if (boundItemId != null) {
        widget.store.itemNotifier(boundItemId!).removeListener(refresh);
        widget.store.releaseItemNotifier(boundItemId!);
      }
      boundItemId = next.id;
      widget.store.itemNotifier(next.id).addListener(refresh);
    }
    setState(() {
      item = next;
      boundGeneration = widget.store.generation.path;
      deleted = false;
      if (documentChanged) {
        nativeQuery = '';
        findEpoch++;
        pdfEpoch++;
        debounce?.cancel();
        searcher?.removeListener(searchUpdated);
        searcher?.dispose();
        searcher = null;
        indexedMatches = [];
        searchMatches = [];
        activeMatch = -1;
        finding = false;
        indexedFindPending = false;
        failure = null;
        passwordCancelled = false;
        passwordAttempts = 0;
        pdfReady = false;
        pdfReference = null;
        pdf = PdfViewerController();
        total = 0;
        page = next.page.clamp(1, 1 << 30);
        _loadOpeningImage();
        _queuedPage = page;
        _writeRevision++;
        _pageWrite = Future.value();
        _opened = identityChanged
            ? DateTime.now().millisecondsSinceEpoch
            : next.data['opened'] as int? ?? _opened;
        checking = true;
        imageTransform.value = Matrix4.identity();
      }
    });
    if (identityChanged) {
      unawaited(widget.store.updateItem(next.id, {'opened': _opened}));
      unawaited(widget.store.setSetting('resumeItem', next.id));
      unawaited(widget.store.setSetting('continueItem', next.id));
    }
    if (documentChanged) {
      unawaited(check());
      if (!pdfMounted && next.type == 'pdf' && _routeAnimation == null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _schedulePdfMount(),
        );
      }
    }
    if (!documentChanged && indexChanged && find.text.trim().isNotEmpty) {
      if (next.state != 'indexing') {
        indexSearchDebounce?.cancel();
        indexSearchDebounce = null;
        unawaited(runFind(reuseNative: true));
      } else {
        indexSearchDebounce ??= Timer(const Duration(seconds: 1), () {
          indexSearchDebounce = null;
          if (mounted && find.text.trim().isNotEmpty) {
            unawaited(runFind(reuseNative: true));
          }
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _findSuspended = true;
      _cancelReaderIndexing();
      findDebounce?.cancel();
      indexSearchDebounce?.cancel();
      indexSearchDebounce = null;
      findEpoch++;
      searcher?.resetTextSearch();
      nativeQuery = '';
      nativeFindPending = false;
      indexedFindPending = false;
      finding = false;
      unawaited(persistPage());
    } else {
      _findSuspended = false;
      unawaited(refresh());
      unawaited(check());
      if (find.text.trim().isNotEmpty) unawaited(runFind());
      _indexOpenedIfNeeded();
    }
  }

  @override
  void dispose() {
    _cancelReaderIndexing();
    widget.store.readerPreview.cancel(this);
    _openingImage?.dispose();
    _detachRoute();
    WidgetsBinding.instance.removeObserver(this);
    findEpoch++;
    widget.store.removeListener(storageChanged);
    if (boundItemId != null) {
      widget.store.itemNotifier(boundItemId!).removeListener(refresh);
      widget.store.releaseItemNotifier(boundItemId!);
    }
    debounce?.cancel();
    findDebounce?.cancel();
    indexSearchDebounce?.cancel();
    searcher?.removeListener(searchUpdated);
    searcher?.dispose();
    imageTransform.dispose();
    viewport.dispose();
    find.dispose();
    findFocus.dispose();
    if (item.type == 'pdf') unawaited(persistPage());
    WidgetSync.request(delay: const Duration(seconds: 2));
    super.dispose();
  }

  void _indexOpenedIfNeeded() {
    if (!mounted || _findSuspended || !pdf.isReady || item.state != 'failed') {
      return;
    }
    unawaited(
      widget.indexer.indexOpened(
        item,
        documentReference(),
        cancellation: _readerIndexCancellation,
      ),
    );
  }

  Future<void> persistPage() {
    debounce?.cancel();
    if (item.type != 'pdf' || page == _queuedPage || missing || deleted) {
      return _pageWrite;
    }
    final revision = ++_writeRevision;
    _queuedPage = page;
    return _pageWrite = widget.store
        .saveReadingPage(
          id: item.id,
          fileId: item.fileId,
          generationPath: boundGeneration!,
          opened: _opened,
          page: page,
        )
        .catchError((Object error) {
          if (revision != _writeRevision) return;
          _queuedPage = -1; // Retry on the next flush, even at the same page.
          if (mounted && ModalRoute.isCurrentOf(context) == true) {
            feedback(context, readableError(error));
          } else {
            debugPrint('Reading position could not be saved: $error');
          }
        });
  }

  void back() {
    if (mounted && ModalRoute.isCurrentOf(context) == true) {
      Navigator.pop(context);
    }
  }

  Future<String?> password() async {
    final epoch = pdfEpoch;
    final value = await studliDialog<String>(
      context: context,
      builder: (context) => _PasswordDialog(retry: passwordAttempts++ > 0),
    );
    if (!mounted || epoch != pdfEpoch) return null;
    if (value == null) {
      // The reader dismissed the prompt. That is not a broken file (L4): the
      // document stays locked and the screen offers the prompt again.
      passwordCancelled = true;
      failure = FailureKind.password;
    }
    return value;
  }

  /// Opens the password prompt again against a fresh document reference, so
  /// the engine asks for the password instead of replaying the failure.
  void retryPassword() {
    if (!mounted) return;
    setState(() {
      passwordCancelled = false;
      failure = null;
      passwordAttempts = 0;
      pdfReady = false;
      total = 0;
      pdfReference = null;
      pdfEpoch++;
      findEpoch++;
      indexedMatches = [];
      searchMatches = [];
      searcher?.removeListener(searchUpdated);
      searcher?.dispose();
      searcher = null;
      pdf = PdfViewerController();
    });
  }

  Future<void> jump() async {
    if (!pdf.isReady) return;
    stopPdfMotion();
    final epoch = pdfEpoch;
    final reference = documentReference();
    final number = await reference.resolveListenable().useDocument(
      (document) => sheet<int>(
        context,
        PdfPageBrowser(document: document, page: page, bookmarks: bookmarks),
      ),
      ensureLoaded: false,
    );
    if (mounted && epoch == pdfEpoch && number != null) goToPage(number);
  }

  Future<void> runFind({bool reuseNative = false}) async {
    if (!mounted || _findSuspended) return;
    final query = find.text.trim();
    reuseNative =
        reuseNative &&
        nativeQuery == query &&
        !(findDebounce?.isActive ?? false);
    findDebounce?.cancel();
    findDebounce = null;
    final epoch = ++findEpoch;
    final id = item.id;
    preferredSearchMatch =
        reuseNative && activeMatch >= 0 && activeMatch < matches.length
        ? matches[activeMatch]
        : null;
    activeQuery = query;
    indexedFindPending = true;
    indexedMatches = [];
    searchMatches = [];
    activeMatch = -1;
    findError = null;
    if (!reuseNative) searcher?.resetTextSearch();
    if (query.isEmpty) {
      setState(() {
        finding = false;
        indexedFindPending = false;
      });
      return;
    }
    setState(() => finding = true);
    nativeFindPending = reuseNative
        ? (searcher?.isSearching ?? false)
        : pdf.isReady && searcher != null;
    if (pdf.isReady && !reuseNative) {
      nativeQuery = query;
      searcher?.startTextSearch(
        query,
        goToFirstMatch: false,
        searchImmediately: true,
      );
    }
    final found = <DataRow>[];
    try {
      for (var offset = 0; ; offset += 128) {
        if (!mounted ||
            epoch != findEpoch ||
            item.id != id ||
            find.text.trim() != query) {
          return;
        }
        final rows = await widget.store.pageTexts(
          id,
          limit: 128,
          offset: offset,
        );
        if (!mounted ||
            epoch != findEpoch ||
            item.id != id ||
            find.text.trim() != query) {
          return;
        }
        for (final row in rows) {
          if (readerPhraseMatches(row['text'] as String, query)) found.add(row);
        }
        if (rows.length < 128) break;
      }
      setState(() {
        indexedMatches = found;
        rebuildMatches();
        indexedFindPending = false;
      });
      finishFind();
    } catch (error) {
      if (mounted && epoch == findEpoch) {
        setState(() {
          indexedFindPending = false;
          findError = 'Search failed';
        });
        finishFind();
        feedback(context, readableError(error));
      }
    }
  }

  Future<void> extracted() async {
    final rows = await widget.store.pageTexts(item.id);
    final text = rows.map((r) => r['text'] as String).join('\n\n');
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: PreferredSize(
            preferredSize: Size.fromHeight(
              (MediaQuery.textScalerOf(context).scale(15) * 2.7 + 12).clamp(
                56,
                140,
              ),
            ),
            child: ReaderChrome(
              visible:
                  chromeVisible || MediaQuery.accessibleNavigationOf(context),
              direction: -1,
              child: AppBar(title: const Text('Extracted text')),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                item.title,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text('Saved screenshot · ${item.subjectName}'),
              const SizedBox(height: 24),
              const Text(
                'TEXT FOUND IN IMAGE',
                style: TextStyle(fontSize: 11, letterSpacing: .5),
              ),
              const SizedBox(height: 16),
              SelectableText(
                text.isEmpty
                    ? 'Text is not ready yet. ${item.coverage}.'
                    : text,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              const Text('Extracted text can contain recognition mistakes.'),
              PressScale(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Back to image'),
                ),
              ),
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SearchPage(
                        store: widget.store,
                        indexer: widget.indexer,
                        childRoute: true,
                      ),
                    ),
                  ),
                  child: const Text('Find in search'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> relink() async {
    List<IncomingFile> files = [];
    try {
      files = await PlatformBridge.pick(images: item.type == 'image');
      if (files.isEmpty) return;
      if (files.first.type != item.type) {
        throw const FormatException('Choose the same kind of file.');
      }
      final next = await widget.store.relink(item.id, files.first);
      if (!mounted) return;
      bindMaterial(next, replacement: true);
      widget.indexer.kick();
    } catch (e) {
      if (mounted) feedback(context, readableError(e));
    } finally {
      await PlatformBridge.clearIncoming(
        files.map((f) => f.path).where((p) => p.isNotEmpty).toList(),
      ).catchError((_) {});
    }
  }

  Widget tools() => TextField(
    key: const ValueKey('pdf-find'),
    controller: find,
    focusNode: findFocus,
    onChanged: (_) => scheduleFind(),
    onSubmitted: (_) => runFind(),
    textInputAction: TextInputAction.search,
    decoration: const InputDecoration(
      labelText: 'Find in PDF',
      isDense: true,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    ),
  );
  void paintMatches(Canvas canvas, Rect pageRect, PdfPage pdfPage) {
    if (activeQuery.isEmpty || activeQuery != find.text.trim()) return;
    final native = searcher?.matches;
    if (native == null) return;
    final current = activeMatch >= 0 && activeMatch < matches.length
        ? matches[activeMatch].nativeIndex
        : null;
    final range = searcher?.getMatchesRangeForPage(pdfPage.pageNumber);
    if (range == null) return;
    for (var index = range.start; index < range.end; index++) {
      final match = native[index];
      if (match.pageNumber != pdfPage.pageNumber) continue;
      final rect = match.bounds
          .toRect(page: pdfPage, scaledPageSize: pageRect.size)
          .translate(pageRect.left, pageRect.top);
      canvas.drawRect(
        rect,
        Paint()
          ..color = index == current
              ? const Color(0x99ffb347)
              : const Color(0x66ffd966),
      );
    }
  }

  PdfDocumentRefFile documentReference() {
    final path = widget.store.fileFor(item.fileId!).path;
    // A store refresh can rebuild this page while the native PDF engine starts.
    // Keep the reference stable so the viewer's pending load is not abandoned.
    if (pdfReference?.file != path) {
      pdfReference = PdfDocumentRefFile(path, passwordProvider: password);
    }
    return pdfReference!;
  }

  Widget document() {
    final epoch = pdfEpoch;
    return PdfViewer(
      // A new epoch means a new document reference: the engine asks for the
      // password again instead of replaying the previous failure (L4).
      key: ValueKey(pdfEpoch),
      documentReference(),
      controller: pdf,
      initialPageNumber: page.clamp(1, item.total > 0 ? item.total : 1000000),
      params: PdfViewerParams(
        // pdfrx's default fling stops sooner than a normal Flutter scroll.
        scrollPhysics: const ClampingScrollPhysics(),
        viewerOverlayBuilder: (context, size, handleLinkTap) => [
          if (!horizontalPages && total > 1)
            PdfViewerScrollThumb(
              controller: pdf,
              orientation: ScrollbarOrientation.right,
              thumbSize: const Size(40, 48),
              margin: 4,
              thumbBuilder: (context, size, number, controller) => Listener(
                onPointerDown: (_) {
                  pdfGestureEpoch++;
                  viewport.stop();
                  if (pdf.isReady) pdf.stopInteractiveViewerAnimation();
                },
                child: Semantics(
                  label: 'Page ${number ?? page} of $total',
                  onIncrease: () => goToPage((number ?? page) + 1),
                  onDecrease: () => goToPage((number ?? page) - 1),
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${number ?? page}',
                          maxLines: 1,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
        onInteractionStart: pdfStart,
        onInteractionUpdate: pdfUpdate,
        onInteractionEnd: pdfEnd,
        onKey: (_, _, _) {
          stopPdfMotion();
          return null;
        },
        onGeneralTap: (context, controller, details) {
          if (details.tapOn == PdfViewerPart.selectedText) return false;
          if (details.type == PdfViewerGeneralTapType.doubleTap) {
            final fit = fitZoom(page);
            final zoomOut =
                controller.currentZoom > fit * (1 + Motion.fitTolerance);
            final focal = details.localPosition;
            final ratio = fit * 2 / controller.currentZoom;
            animateViewport(
              zoomOut
                  ? controller.calcMatrixForFit(pageNumber: page)!
                  : (Matrix4.identity()
                      ..translateByDouble(focal.dx, focal.dy, 0, 1)
                      ..scaleByDouble(ratio, ratio, 1, 1)
                      ..translateByDouble(-focal.dx, -focal.dy, 0, 1)
                      ..multiply(controller.value)),
              document: true,
            );
            return true;
          }
          if (details.type == PdfViewerGeneralTapType.tap && !showFind) {
            stopPdfMotion();
            toggleChrome();
          }
          return false;
        },
        pageDropShadow: null,
        layoutPages: horizontalPages
            ? (pages, params) {
                final height =
                    pages.fold(
                      0.0,
                      (height, page) =>
                          height > page.height ? height : page.height,
                    ) +
                    params.margin * 2;
                final rectangles = <Rect>[];
                var x = params.margin;
                for (final page in pages) {
                  rectangles.add(
                    Rect.fromLTWH(
                      x,
                      (height - page.height) / 2,
                      page.width,
                      page.height,
                    ),
                  );
                  x += page.width + params.margin;
                }
                return PdfPageLayout(
                  pageLayouts: rectangles,
                  documentSize: Size(x, height),
                );
              }
            : null,
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? warmCharcoal
            : const Color(0xfff1efe9),
        onDocumentChanged: (d) {
          if (mounted && epoch == pdfEpoch) {
            setState(() {
              total = d?.pages.length ?? 0;
              if (total > 0) page = page.clamp(1, total);
            });
            if (find.text.isNotEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) => runFind());
            }
          }
        },
        onPageChanged: (n) {
          if (!mounted || epoch != pdfEpoch || n == null) return;
          if (!pdfReady) return;
          setState(() => page = n);
          _queuePreview();
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 350), persistPage);
        },
        pagePaintCallbacks: [paintMatches],
        onViewerReady: (document, controller) async {
          if (!mounted || epoch != pdfEpoch) return;
          final target = page.clamp(1, document.pages.length);
          page = target;
          if (controller.pageNumber != target) {
            await controller.goToPage(
              pageNumber: target,
              duration: Duration.zero,
            );
            if (!mounted || epoch != pdfEpoch) return;
          }
          searcher?.dispose();
          searcher = PdfTextSearcher(controller)..addListener(searchUpdated);
          _indexOpenedIfNeeded();
          if (find.text.isNotEmpty) runFind();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || epoch != pdfEpoch) return;
            setState(() => pdfReady = true);
            _queuePreview();
            if (target != _queuedPage) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 350), persistPage);
            }
          });
          WidgetsBinding.instance.scheduleFrame();
        },
        errorBannerBuilder: (context, error, stack, d) {
          if (!mounted || epoch != pdfEpoch) return const SizedBox.shrink();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && epoch == pdfEpoch && !pdfReady) {
              setState(() => pdfReady = true);
            }
          });
          // A locked file, a damaged file and a missing file are not the same
          // failure (L4/C4).
          final locked =
              failure == FailureKind.password ||
              passwordCancelled ||
              error is PdfPasswordException;
          final gone = !locked && missing;
          failure = locked
              ? FailureKind.password
              : gone
              ? FailureKind.missing
              : FailureKind.corrupt;
          return EmptyState.failed(
            title: locked
                ? 'PDF locked'
                : gone
                ? 'PDF missing'
                : 'PDF could not open',
            body: locked
                ? 'Enter the password to open this PDF.'
                : gone
                ? 'This copy is missing; choose the file again.'
                : 'This copy may be damaged; choose the file again.',
            icon: Sketch.pdf,
            action: locked
                ? PressScale(
                    child: FilledButton(
                      onPressed: retryPassword,
                      child: const Text('Enter password'),
                    ),
                  )
                : PressScale(
                    child: FilledButton(
                      onPressed: relink,
                      child: const Text('Choose file'),
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget pdfSurface() {
    final duration = Motion.time(context, Motion.fast);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (pdfMounted && !checking)
          IgnorePointer(
            ignoring: !pdfReady,
            // Let pdfrx paint behind the cover while positioning the page.
            child: document(),
          ),
        // Keep the paper in the same bounds from the first frame through
        // file verification. Remove its ticker as soon as the dissolve ends.
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: duration,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: pdfReady
                  ? null
                  : ColoredBox(
                      key: ValueKey(pdfEpoch),
                      color: Theme.of(context).brightness == Brightness.dark
                          ? warmCharcoal
                          : const Color(0xfff1efe9),
                      child: _openingImage == null || checking || missing
                          ? const _PaperSkeleton()
                          : RawImage(image: _openingImage, fit: BoxFit.contain),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (item.type == 'note') {
      return NoteEditorPage(store: widget.store, item: item);
    }

    final toolbarHeight =
        (MediaQuery.textScalerOf(context).scale(15) * 2.7 + 12).clamp(
          56.0,
          140.0,
        );
    final chrome = chromeVisible || MediaQuery.accessibleNavigationOf(context);
    final statusTop = MediaQuery.paddingOf(context).top;
    measureDock();
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          unawaited(persistPage());
          unawaited(
            widget.store
                .clearReaderResume(item.id, boundGeneration!, _opened)
                .catchError(
                  (Object e) => debugPrint('Could not clear reader resume: $e'),
                ),
          );
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: item.type != 'pdf',
        body: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedPadding(
              duration: Motion.time(context, Motion.chrome),
              curve: Curves.fastEaseInToSlowEaseOut,
              padding: item.type == 'pdf' && !missing
                  // Reserve the same reading bounds with controls visible or
                  // hidden. Showing controls never covers a page's first line,
                  // and a drag never triggers a viewport-resize animation.
                  ? EdgeInsets.only(top: pdfTopInset, bottom: pdfBottomInset)
                  : EdgeInsets.only(
                      top: chrome ? statusTop + toolbarHeight : 0,
                      bottom: chrome ? dockHeight : 0,
                    ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  checking && item.type != 'pdf'
                      ? const Center(
                          child: DelayedLoader(
                            child: CircularProgressIndicator(),
                          ),
                        )
                      : missing
                      ? ListView(
                          children: [
                            EmptyState.failed(
                              title: 'This file is unavailable.',
                              body: deleted
                                  ? 'This material was removed; return to the library.'
                                  : 'This copy is missing; choose the file again.',
                              icon: Sketch.pdf,
                              action: PressScale(
                                child: FilledButton(
                                  onPressed: deleted ? back : relink,
                                  child: Text(
                                    deleted ? 'Back to library' : 'Choose file',
                                  ),
                                ),
                              ),
                            ),
                            PressScale(
                              child: TextButton(
                                // The file is already gone, so deleting the
                                // record is the only action that makes sense
                                // here. The confirmation stays, because it is
                                // still destructive.
                                onPressed: () => materialActions(
                                  context,
                                  widget.store,
                                  widget.indexer,
                                  item,
                                  onDeleted: back,
                                  initialChoice: 'delete',
                                ),
                                child: const Text('Remove missing material'),
                              ),
                            ),
                          ],
                        )
                      : item.type == 'pdf'
                      ? pdfSurface()
                      : MotionImageViewer(
                          key: ValueKey(item.fileId),
                          store: widget.store,
                          item: item,
                          controller: imageTransform,
                          onDismiss: back,
                          onToggleChrome: toggleChrome,
                          onInteraction: readingInteraction,
                          onChanged: bindMaterial,
                        ),
                  if (!chromeVisible)
                    Positioned(
                      right: 8,
                      bottom: 8 + MediaQuery.paddingOf(context).bottom,
                      child: SketchButton(
                        Sketch.more,
                        label: chromeVisible
                            ? 'Hide reader controls'
                            : 'Show reader controls',
                        onPressed: toggleChrome,
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: chrome ? 1 : 0,
                  duration: Motion.time(context, Motion.chrome),
                  curve: Curves.fastEaseInToSlowEaseOut,
                  child: item.type == 'pdf'
                      ? SizedBox(
                          height: pdfTopInset,
                          child: ColoredBox(
                            color: Theme.of(context).colorScheme.surface,
                          ),
                        )
                      : _ReaderFade(solid: statusTop + toolbarHeight),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ReaderChrome(
                visible: chrome,
                direction: -1,
                child: AppBar(
                  toolbarHeight: toolbarHeight,
                  leading: SketchButton(
                    Sketch.back,
                    label: 'Back',
                    onPressed: back,
                  ),
                  title: showFind && item.type == 'pdf'
                      ? tools()
                      : Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                  actions: [
                    if (item.type == 'pdf')
                      SketchButton(
                        showFind ? Sketch.close : Sketch.search,
                        label: showFind ? 'Close search' : 'Find in this PDF',
                        onPressed: pdf.isReady ? toggleFind : null,
                      ),
                    if (item.type != 'pdf')
                      SketchButton(
                        Sketch.heart,
                        label: item.favorite
                            ? 'Remove from favorites'
                            : 'Add to favorites',
                        filled: item.favorite,
                        onPressed: () =>
                            toggleFavoriteWithUndo(context, widget.store, item),
                      ),
                    if (!showFind)
                      SketchButton(
                        Sketch.more,
                        label: 'File actions',
                        onPressed: () => materialActions(
                          context,
                          widget.store,
                          widget.indexer,
                          item,
                          onDeleted: back,
                          onPages: item.type == 'pdf' && pdf.isReady
                              ? jump
                              : null,
                          onLayout: item.type == 'pdf' && pdf.isReady
                              ? changeLayout
                              : null,
                          horizontalPages: horizontalPages,
                          onZoom: item.type == 'pdf' && pdf.isReady
                              ? fitPage
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (item.type != 'pdf' || failure == null && !missing)
              Positioned(
                left: 0,
                right: 0,
                bottom: item.type == 'pdf'
                    ? MediaQuery.viewInsetsOf(context).bottom
                    : 0,
                child: ReaderChrome(
                  visible: chrome,
                  direction: 1,
                  child: SafeArea(
                    top: false,
                    key: dockKey,
                    child: Padding(
                      padding: item.type == 'pdf'
                          ? const EdgeInsets.fromLTRB(12, 8, 12, 12)
                          : const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: StudliFrost(
                        radius: 32,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: item.type == 'pdf'
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (showFind && find.text.isNotEmpty)
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Semantics(
                                              liveRegion: true,
                                              child: Text(
                                                matchPosition,
                                                textAlign: TextAlign.center,
                                                style: Theme.of(
                                                  context,
                                                ).textTheme.labelMedium,
                                              ),
                                            ),
                                          ),
                                          SketchButton(
                                            Sketch.previous,
                                            label: 'Previous match',
                                            onPressed: hasMatches
                                                ? () => nextMatch(-1)
                                                : null,
                                          ),
                                          SketchButton(
                                            Sketch.arrow,
                                            label: 'Next match',
                                            onPressed: hasMatches
                                                ? () => nextMatch(1)
                                                : null,
                                          ),
                                        ],
                                      ),
                                    if (!pdfReady && total == 0)
                                      const SizedBox(
                                        height: 48,
                                        child: Center(
                                          child: Text('Opening PDF…'),
                                        ),
                                      )
                                    else
                                      PdfReaderToolbar(
                                        page: page,
                                        total: total,
                                        enabled: pdf.isReady && total > 0,
                                        bookmarked: bookmarks.contains(page),
                                        onPage: goToPage,
                                        onPrevious: pdf.isReady && page > 1
                                            ? () => goToPage(page - 1)
                                            : null,
                                        onNext: pdf.isReady && page < total
                                            ? () => goToPage(page + 1)
                                            : null,
                                        onFit: pdf.isReady ? fitPage : null,
                                        onBookmark: pdf.isReady
                                            ? bookmark
                                            : null,
                                      ),
                                  ],
                                )
                              : Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    AppIconButton(
                                      icon: AppIcons.minus,
                                      semanticLabel: 'Zoom out',
                                      onPressed: () => animateViewport(
                                        Matrix4.diagonal3Values(
                                          (imageTransform.value
                                                      .getMaxScaleOnAxis() /
                                                  1.3)
                                              .clamp(1, 6),
                                          (imageTransform.value
                                                      .getMaxScaleOnAxis() /
                                                  1.3)
                                              .clamp(1, 6),
                                          1,
                                        ),
                                      ),
                                    ),
                                    ListenableBuilder(
                                      listenable: imageTransform,
                                      builder: (context, _) => Text(
                                        '${(imageTransform.value.getMaxScaleOnAxis() * 100).round()}%',
                                      ),
                                    ),
                                    AppIconButton(
                                      icon: AppIcons.add,
                                      semanticLabel: 'Zoom in',
                                      onPressed: () => animateViewport(
                                        Matrix4.diagonal3Values(
                                          (imageTransform.value
                                                      .getMaxScaleOnAxis() *
                                                  1.3)
                                              .clamp(1, 6),
                                          (imageTransform.value
                                                      .getMaxScaleOnAxis() *
                                                  1.3)
                                              .clamp(1, 6),
                                          1,
                                        ),
                                      ),
                                    ),
                                    PressScale(
                                      child: TextButton(
                                        onPressed: () =>
                                            animateViewport(Matrix4.identity()),
                                        child: const Text('Fit'),
                                      ),
                                    ),
                                    PressScale(
                                      child: TextButton(
                                        onPressed: extracted,
                                        child: const Text(
                                          'View extracted text',
                                        ),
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
          ],
        ),
      ),
    );
  }
}

class _ReaderFade extends StatelessWidget {
  final double solid;
  const _ReaderFade({required this.solid});
  @override
  Widget build(BuildContext context) {
    const tail = 46.0;
    final surface = Theme.of(context).colorScheme.surface;
    return SizedBox(
      height: solid + tail,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [surface, surface, surface.withValues(alpha: 0)],
            stops: [0, solid / (solid + tail), 1],
          ),
        ),
      ),
    );
  }
}

Future<void> shareMaterial(LibraryStore store, MaterialItem item) async {
  String path, name, mime;
  if (item.type == 'note') {
    final file = File(p.join(store.root.path, 'temporary', '${item.id}.txt'));
    await file.writeAsString('${item.title}\n\n${item.body}', flush: true);
    path = file.path;
    name = '${item.title}.txt';
    mime = 'text/plain';
  } else {
    path = store.fileFor(item.fileId!).path;
    name = item.filename;
    mime = item.type == 'pdf'
        ? 'application/pdf'
        : p.extension(name).toLowerCase() == '.png'
        ? 'image/png'
        : p.extension(name).toLowerCase() == '.webp'
        ? 'image/webp'
        : 'image/jpeg';
  }
  await PlatformBridge.share(path, name, mime);
}

Future<void> toggleFavoriteWithUndo(
  BuildContext context,
  LibraryStore store,
  MaterialItem item,
) async {
  Haptics.favorite(context);
  await store.toggleFavorite(item);
  if (!context.mounted) return;
  feedback(
    context,
    item.favorite ? 'Removed from favorites.' : 'Added to favorites.',
    action: SnackBarAction(
      label: 'Undo',
      onPressed: () async {
        try {
          await store.updateItem(item.id, {
            'favorite': item.favorite ? 1 : 0,
            'favorited': item.data['favorited'],
          });
        } catch (error) {
          if (context.mounted) feedback(context, readableError(error));
        }
      },
    ),
  );
}

Future<void> materialActions(
  BuildContext context,
  LibraryStore store,
  LibraryIndexer indexer,
  MaterialItem item, {
  VoidCallback? onDeleted,
  VoidCallback? onZoom,
  VoidCallback? onPages,
  VoidCallback? onLayout,
  bool horizontalPages = false,
  String? initialChoice,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final choice =
      initialChoice ??
      await sheet<String>(
        context,
        SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              sheetHeader(context, item.title),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item.kind} · ${item.subjectName} · ${formatBytes(item.size)}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(item.coverage),
                    if (item.filename.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.filename,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    if (item.details.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(item.details),
                    ],
                  ],
                ),
              ),
              const Divider(),
              for (final action in <(String, String, Sketch)>[
                if (onPages != null) ('pages', 'Pages & bookmarks', Sketch.pdf),
                if (onLayout != null)
                  (
                    'layout',
                    horizontalPages ? 'Scroll vertically' : 'Flip horizontally',
                    Sketch.reorder,
                  ),
                if (onZoom != null) ('zoom', 'Fit page', Sketch.pdf),
                (
                  'edit',
                  item.type == 'note' ? 'Edit note' : 'Edit title & details',
                  Sketch.edit,
                ),
                ('move', 'Move to another subject', Sketch.move),
                (
                  'favorite',
                  item.favorite ? 'Remove from favorites' : 'Add to favorites',
                  Sketch.heart,
                ),
                ('share', 'Share material', Sketch.share),
                if (item.type != 'note' && item.state != 'complete')
                  ('retry', 'Retry text indexing', Sketch.refresh),
                ('delete', 'Delete material', Sketch.trash),
              ])
                PressScale(
                  child: ListTile(
                    leading: SketchIcon(action.$3),
                    title: Text(action.$2),
                    minVerticalPadding: 12,
                    onTap: () => Navigator.pop(context, action.$1),
                  ),
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      );
  if (!context.mounted) return;
  try {
    switch (choice) {
      case 'pages':
        onPages?.call();
      case 'layout':
        onLayout?.call();
      case 'zoom':
        onZoom?.call();
      case 'favorite':
        await toggleFavoriteWithUndo(context, store, item);
      case 'share':
        await shareMaterial(store, item);
      case 'retry':
        await indexer.retry(item.id);
        if (context.mounted) feedback(context, 'Text indexing queued.');
      case 'edit':
        if (item.type == 'note') {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NoteEditorPage(store: store, item: item),
            ),
          );
        } else {
          await sheet(context, _MaterialEditor(store: store, item: item));
        }
      case 'move':
        await sheet(
          context,
          _MaterialEditor(store: store, item: item, moveOnly: true),
        );
      case 'delete':
        final confirmed = await studliDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete this material?'),
            content: Text(
              '${item.title} will be removed from ${item.subjectName} and Studli. The original file is untouched.',
            ),
            actions: [
              PressScale(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep it'),
                ),
              ),
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete material'),
                ),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        if (context.mounted) {
          Haptics.error(context);
        }
        await store.deleteItem(item.id);
        onDeleted?.call();
        messenger.removeCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Material deleted.'),
            duration: Motion.undo,
            dismissDirection: DismissDirection.horizontal,
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                final undone = await store.undoDelete(item.id);
                if (!undone) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('The Undo period has ended.')),
                  );
                }
              },
            ),
          ),
        );
    }
  } catch (e) {
    if (context.mounted) feedback(context, readableError(e));
  }
}

class _MaterialEditor extends StatefulWidget {
  final LibraryStore store;
  final MaterialItem item;
  final bool moveOnly;
  const _MaterialEditor({
    required this.store,
    required this.item,
    this.moveOnly = false,
  });
  @override
  State<_MaterialEditor> createState() => _MaterialEditorState();
}

class _MaterialEditorState extends State<_MaterialEditor> {
  late final title = TextEditingController(text: widget.item.title),
      details = TextEditingController(text: widget.item.details);
  late String? subject = widget.item.subjectId;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    title.dispose();
    details.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      await widget.store.updateItem(
        widget.item.id,
        widget.moveOnly
            ? {'subjectId': subject}
            : {'title': title.text, 'details': details.text},
      );
      if (mounted) {
        if (widget.moveOnly) {
          feedback(
            context,
            'Material moved.',
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => widget.store.updateItem(widget.item.id, {
                'subjectId': widget.item.subjectId,
              }),
            ),
          );
        }
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        sheetHeader(
          context,
          widget.moveOnly ? 'Move this material' : 'Edit material',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
          child: Column(
            children: [
              if (widget.moveOnly)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    widget.item.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              if (widget.moveOnly)
                SubjectSelector(
                  store: widget.store,
                  value: subject,
                  title: 'Move this material to…',
                  onChanged: (v) => setState(() => subject = v),
                )
              else ...[
                TextField(
                  controller: title,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: details,
                  maxLength: 2000,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Details'),
                ),
              ],
              if (error != null) Text(error!),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: PressScale(
                  child: FilledButton(
                    onPressed: busy || subject == null ? null : save,
                    child: Text(
                      busy
                          ? 'Saving…'
                          : widget.moveOnly
                          ? 'Move material'
                          : 'Save changes',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

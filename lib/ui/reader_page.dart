import 'dart:async';
import 'dart:io';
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
    title: const Text('This PDF needs a password.'),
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
              errorText: widget.retry
                  ? 'That password did not open this PDF. Try again.'
                  : null,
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
        const Text(
          'The password is used to open this file on your phone. It is not saved.',
        ),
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
    if (Motion.reduced(context)) {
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
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .10),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: AnimatedBuilder(
          animation: breath,
          builder: (context, _) => Center(
            child: Opacity(
              opacity: .24 + .30 * breath.value,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SketchIcon(Sketch.pdf, size: 28),
                  const SizedBox(height: 12),
                  Text(
                    'Opening paper…',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
            ),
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
  int total = 0;
  bool showFind = false, missing = false, checking = true;
  bool pdfMounted = false, pdfReady = false;
  Animation<double>? _routeAnimation;
  Timer? debounce;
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
  int findEpoch = 0;
  String? boundItemId;
  String? boundGeneration;
  bool deleted = false;
  bool horizontalPages = false;
  bool chromeVisible = true;
  final dockKey = GlobalKey();
  double dockHeight = 0;
  void measureDock() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = dockKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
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
    viewport.stop();
    if (document && pdf.isReady) pdf.stopInteractiveViewerAnimation();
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

  void readingInteraction() {
    viewport.stop();
    if (chromeVisible &&
        !showFind &&
        !MediaQuery.accessibleNavigationOf(context)) {
      setState(() => chromeVisible = false);
    }
  }

  List<DataRow> indexedMatches = [];
  List<int> get bookmarks =>
      (widget.store.settings['bookmarks:${item.id}'] as List? ?? [])
          .cast<int>();
  Future<void> bookmark() async {
    final pages = [...bookmarks];
    pages.contains(page) ? pages.remove(page) : pages.add(page);
    pages.sort();
    await widget.store.setSetting('bookmarks:${item.id}', pages);
  }

  bool get hasMatches =>
      (searcher?.matches.isNotEmpty ?? false) || indexedMatches.isNotEmpty;
  String get matchPosition {
    if (searcher?.matches.isNotEmpty ?? false) {
      return '${(searcher?.currentIndex ?? 0) + 1} of ${searcher!.matches.length} ${searcher!.matches.length == 1 ? 'match' : 'matches'}';
    }
    if (indexedMatches.isEmpty) return 'No matches';
    final index = indexedMatches.indexWhere((r) => r['page'] == page);
    return '${index < 0 ? 0 : index + 1} of ${countLabel(indexedMatches.length, 'matching page')}';
  }

  void nextMatch(int delta) {
    if (searcher?.matches.isNotEmpty ?? false) {
      delta > 0 ? searcher!.goToNextMatch() : searcher!.goToPrevMatch();
    } else if (indexedMatches.isNotEmpty && pdf.isReady) {
      final index = indexedMatches.indexWhere((r) => r['page'] == page);
      final start = index < 0 ? (delta > 0 ? -1 : 0) : index;
      final next = (start + delta) % indexedMatches.length;
      pdf.goToPage(
        pageNumber: indexedMatches[next]['page'] as int,
        duration: motionTime(context, widget.store),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    boundItemId = item.id;
    boundGeneration = widget.store.generation.path;
    widget.store.addListener(storageChanged);
    widget.store.itemNotifier(boundItemId!).addListener(refresh);
    viewport.addListener(viewportTick);
    find.text = widget.matchQuery ?? '';
    widget.store.updateItem(item.id, {
      'opened': DateTime.now().millisecondsSinceEpoch,
    });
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
    if (!mounted || pdfMounted) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || !animation.isAnimating) {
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

  void repaint() {
    if (mounted) setState(() {});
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
    if (boundGeneration != widget.store.generation.path) unawaited(refresh());
  }

  void bindMaterial(MaterialItem next, {bool replacement = false}) {
    final identityChanged = boundItemId != next.id;
    final documentChanged =
        replacement ||
        identityChanged ||
        item.fileId != next.fileId ||
        boundGeneration != widget.store.generation.path;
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
        findEpoch++;
        pdfEpoch++;
        debounce?.cancel();
        searcher?.removeListener(repaint);
        searcher?.dispose();
        searcher = null;
        indexedMatches = [];
        failure = null;
        passwordCancelled = false;
        passwordAttempts = 0;
        pdfReady = false;
        pdfReference = null;
        pdf = PdfViewerController();
        total = 0;
        page = next.page.clamp(1, 1 << 30);
        checking = true;
        imageTransform.value = Matrix4.identity();
      }
    });
    if (identityChanged) {
      unawaited(
        widget.store.updateItem(next.id, {
          'opened': DateTime.now().millisecondsSinceEpoch,
        }),
      );
      unawaited(widget.store.setSetting('resumeItem', next.id));
      unawaited(widget.store.setSetting('continueItem', next.id));
    }
    if (documentChanged) unawaited(check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      persistPage();
    } else {
      unawaited(refresh());
      unawaited(check());
    }
  }

  @override
  void dispose() {
    _detachRoute();
    WidgetsBinding.instance.removeObserver(this);
    findEpoch++;
    widget.store.removeListener(storageChanged);
    if (boundItemId != null) {
      widget.store.itemNotifier(boundItemId!).removeListener(refresh);
      widget.store.releaseItemNotifier(boundItemId!);
    }
    debounce?.cancel();
    searcher?.removeListener(repaint);
    searcher?.dispose();
    imageTransform.dispose();
    viewport.dispose();
    find.dispose();
    if (item.type == 'pdf') unawaited(persistPage());
    WidgetSync.request(delay: const Duration(seconds: 2));
    super.dispose();
  }

  Future<void> persistPage() async {
    if (item.type == 'pdf') {
      await widget.store.updateItem(item.id, {'page': page});
    }
  }

  Future<void> back() async {
    await persistPage();
    await widget.store.setSetting('resumeItem', null);
    if (mounted) Navigator.pop(context);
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
      searcher?.removeListener(repaint);
      searcher?.dispose();
      searcher = null;
      pdf = PdfViewerController();
    });
  }

  Future<void> jump() async {
    final input = TextEditingController(text: '$page');
    String? error;
    final value = await sheet<int>(
      context,
      StatefulBuilder(
        builder: (context, set) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              sheetHeader(context, 'Go to page'),
              Text('${item.title} · ${countLabel(total, 'page')}'),
              const SizedBox(height: 20),
              TextField(
                controller: input,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Page 1–$total',
                  errorText: error,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                children: [
                  for (final n in [
                    page - 1,
                    page,
                    page + 1,
                  ].where((n) => n > 0 && n <= total))
                    PressScale(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context, n),
                        child: SizedBox(
                          width: 65,
                          child: Column(
                            children: [
                              SizedBox(
                                height: 90,
                                child: PdfPageView(
                                  document: pdf.document,
                                  pageNumber: n,
                                  maximumDpi: 70,
                                ),
                              ),
                              Text('Page $n'),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              PressScale(
                child: FilledButton(
                  onPressed: () {
                    final n = int.tryParse(input.text);
                    if (n == null || n < 1 || n > total) {
                      set(() => error = 'Enter a page between 1 and $total.');
                      return;
                    }
                    Navigator.pop(context, n);
                  },
                  child: const Text('Go to page'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    input.dispose();
    if (mounted && value != null && pdf.isReady) {
      await pdf.goToPage(
        pageNumber: value,
        duration: motionTime(context, widget.store),
      );
    }
  }

  Future<void> runFind() async {
    final epoch = ++findEpoch;
    final id = item.id;
    final query = find.text;
    if (pdf.isReady) searcher?.startTextSearch(query);
    final terms = words(query);
    if (terms.isEmpty) {
      if (mounted) setState(() => indexedMatches = []);
      return;
    }
    final matches = <DataRow>[];
    try {
      for (var offset = 0; ; offset += 128) {
        final pages = await widget.store.pageTexts(
          id,
          limit: 128,
          offset: offset,
        );
        if (!mounted ||
            epoch != findEpoch ||
            item.id != id ||
            find.text != query) {
          return;
        }
        for (final row in pages) {
          final text = normalize(row['text'] as String);
          if (terms.every(text.contains)) matches.add(row);
        }
        if (pages.length < 128) break;
      }
      if (mounted && epoch == findEpoch) {
        setState(() => indexedMatches = matches);
      }
    } catch (error) {
      if (mounted && epoch == findEpoch) {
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
      await check();
      widget.indexer.kick();
    } catch (e) {
      if (mounted) feedback(context, readableError(e));
    } finally {
      await PlatformBridge.clearIncoming(
        files.map((f) => f.path).where((p) => p.isNotEmpty).toList(),
      ).catchError((_) {});
    }
  }

  Widget tools() => ListView(
    children: [
      PressScale(
        child: TextButton.icon(
          onPressed: bookmark,
          icon: BookmarkMark(active: bookmarks.contains(page)),
          label: Text(
            bookmarks.contains(page)
                ? 'Remove page bookmark'
                : 'Bookmark page $page',
          ),
        ),
      ),
      if (bookmarks.isNotEmpty)
        Wrap(
          children: [
            for (final n in bookmarks)
              PressScale(
                child: TextButton(
                  onPressed: () => pdf.goToPage(
                    pageNumber: n,
                    duration: motionTime(context, widget.store),
                  ),
                  child: Text('Page $n'),
                ),
              ),
          ],
        ),
      TextField(
        controller: find,
        onChanged: (_) => runFind(),
        onSubmitted: (_) => runFind(),
        decoration: InputDecoration(
          hintText: 'Find in this PDF',
          suffixIcon: SketchButton(
            Sketch.search,
            label: 'Find',
            onPressed: runFind,
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 48,
            minHeight: 48,
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        '${searcher?.matches.length ?? 0} text ${searcher?.matches.length == 1 ? 'match' : 'matches'} · ${countLabel(indexedMatches.length, 'indexed page')}',
      ),
      for (final row in indexedMatches)
        PressScale(
          child: ListTile(
            title: Text('Page ${row['page']}'),
            subtitle: Text(
              snippetAround(row['text'] as String, words(find.text)),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => pdf.goToPage(
              pageNumber: row['page'] as int,
              duration: motionTime(context, widget.store),
            ),
          ),
        ),
    ],
  );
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
        onInteractionStart: pdfStart,
        onInteractionUpdate: pdfUpdate,
        onInteractionEnd: pdfEnd,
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
            toggleChrome();
          }
          return false;
        },
        viewerOverlayBuilder: (context, size, handleLinkTap) => [
          PdfViewerScrollThumb(
            controller: pdf,
            orientation: horizontalPages
                ? ScrollbarOrientation.bottom
                : ScrollbarOrientation.right,
            thumbSize: const Size(48, 44),
            thumbBuilder: (context, size, number, controller) => Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              child: Center(
                child: Text(
                  '$number',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
          ),
        ],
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
          setState(() => page = n);
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 350), persistPage);
        },
        pagePaintCallbacks: [
          if (searcher != null) searcher!.pageTextMatchPaintCallback,
        ],
        onViewerReady: (document, controller) {
          if (!mounted || epoch != pdfEpoch) return;
          final target = page.clamp(1, document.pages.length);
          page = target;
          if (controller.pageNumber != target) {
            unawaited(
              controller.goToPage(pageNumber: target, duration: Duration.zero),
            );
          }
          searcher?.dispose();
          searcher = PdfTextSearcher(controller)..addListener(repaint);
          if (item.state == 'failed') {
            widget.indexer.indexOpened(item, document);
          }
          if (find.text.isNotEmpty) runFind();
          if (mounted) setState(() => pdfReady = true);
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
                ? 'This PDF is locked.'
                : gone
                ? 'This PDF is gone.'
                : 'This PDF could not open.',
            body: locked
                ? passwordCancelled
                      ? 'You closed the password prompt. Enter it to read this file.'
                      : 'This file needs a password before it can be read here.'
                : gone
                ? 'The copy on this phone is no longer here. Choose the original file again.'
                : 'The copy on this phone may be damaged. Choose the original file again.',
            icon: Sketch.pdf,
            action: locked
                ? PressScale(
                    child: FilledButton(
                      onPressed: retryPassword,
                      child: const Text('Enter the password'),
                    ),
                  )
                : PressScale(
                    child: FilledButton(
                      onPressed: relink,
                      child: const Text('Choose this file again'),
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget pdfSurface() => Stack(
    fit: StackFit.expand,
    children: [
      if (pdfMounted)
        AnimatedOpacity(
          opacity: pdfReady ? 1 : 0,
          duration: Motion.time(context, const Duration(milliseconds: 180)),
          child: document(),
        ),
      if (!pdfReady) const _PaperSkeleton(),
    ],
  );

  /// When the document failed to open, the dock stops promising a page
  /// count and offers the two real ways forward (L4). An "Opening…" that
  /// never resolves was a dead control.
  Widget failureDock() {
    final locked = failure == FailureKind.password;
    final gone = failure == FailureKind.missing;
    final headline = locked
        ? 'This PDF is locked.'
        : gone
        ? 'This PDF is gone.'
        : 'This PDF could not open.';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            headline,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (locked)
              PressScale(
                child: FilledButton(
                  onPressed: retryPassword,
                  child: const Text('Enter password'),
                ),
              ),
            PressScale(
              child: TextButton(
                onPressed: relink,
                child: Text(
                  locked ? 'Choose file again' : 'Choose this file again',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (item.type == 'note') {
      return NoteEditorPage(store: widget.store, item: item);
    }
    final wide = MediaQuery.sizeOf(context).width >= 700;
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
          unawaited(widget.store.setSetting('resumeItem', null));
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedPadding(
              duration: Motion.time(context, Motion.chrome),
              curve: Curves.fastEaseInToSlowEaseOut,
              padding: EdgeInsets.only(
                top: chrome ? statusTop + toolbarHeight : 0,
                bottom: chrome ? dockHeight : 0,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  checking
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
                              body:
                                  'Studli can no longer open ${item.filename}. Your other subjects and materials are still here.',
                              icon: Sketch.pdf,
                              action: PressScale(
                                child: FilledButton(
                                  onPressed: deleted ? back : relink,
                                  child: Text(
                                    deleted
                                        ? 'Back to library'
                                        : 'Choose this file again',
                                  ),
                                ),
                              ),
                            ),
                            PressScale(
                              child: TextButton(
                                onPressed: () => materialActions(
                                  context,
                                  widget.store,
                                  widget.indexer,
                                  item,
                                  onDeleted: back,
                                ),
                                child: const Text('Remove missing material'),
                              ),
                            ),
                          ],
                        )
                      : item.type == 'pdf'
                      ? Row(
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  if (showFind && !wide)
                                    SizedBox(
                                      height: 220,
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: tools(),
                                      ),
                                    ),
                                  Expanded(child: pdfSurface()),
                                ],
                              ),
                            ),
                            if (wide)
                              SizedBox(
                                width: 250,
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: tools(),
                                ),
                              ),
                          ],
                        )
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
                  child: _ReaderFade(solid: statusTop + toolbarHeight),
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
                  title: Column(
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(fontSize: 15),
                      ),
                      Text(
                        '${item.subjectName} · ${item.type == 'image'
                            ? 'Image'
                            : total == 0
                            ? 'PDF'
                            : '$total ${total == 1 ? 'page' : 'pages'}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                  actions: [
                    if (item.type == 'pdf')
                      AppIconButton(
                        icon: horizontalPages
                            ? AppIcons.arrowsV
                            : AppIcons.arrowsH,
                        semanticLabel: horizontalPages
                            ? 'Scroll pages vertically'
                            : 'Flip pages horizontally',
                        onPressed: () {
                          pdfGestureEpoch++;
                          setState(() => horizontalPages = !horizontalPages);
                          pdf.invalidate();
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted || !pdf.isReady) return;
                            final matrix = pdf.calcMatrixForFit(
                              pageNumber: page,
                            );
                            if (matrix != null) {
                              animateViewport(matrix, document: true);
                            }
                          });
                        },
                      ),
                    if (item.type == 'pdf')
                      SketchButton(
                        Sketch.search,
                        label: 'Find in this PDF',
                        onPressed: () => setState(() => showFind = !showFind),
                      ),
                    SketchButton(
                      Sketch.heart,
                      label: item.favorite
                          ? 'Remove from favorites'
                          : 'Add to favorites',
                      filled: item.favorite,
                      onPressed: () =>
                          toggleFavoriteWithUndo(context, widget.store, item),
                    ),
                    SketchButton(
                      Sketch.more,
                      label: 'File actions',
                      onPressed: () => materialActions(
                        context,
                        widget.store,
                        widget.indexer,
                        item,
                        onDeleted: back,
                        onChrome: toggleChrome,
                        onZoom: item.type != 'pdf'
                            ? null
                            : () {
                                if (!pdf.isReady) return;
                                final fit = fitZoom(page);
                                animateViewport(
                                  pdf.currentZoom >
                                          fit * (1 + Motion.fitTolerance)
                                      ? pdf.calcMatrixForFit(pageNumber: page)!
                                      : pdf.calcMatrixFor(
                                          pdf.centerPosition,
                                          zoom:
                                              pdf.currentZoom <=
                                                  fit *
                                                      (1 + Motion.fitTolerance)
                                              ? fit * 2
                                              : fit,
                                        ),
                                  document: true,
                                );
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ReaderChrome(
                visible: chrome,
                direction: 1,
                child: SafeArea(
                  key: dockKey,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: StudliFrost(
                      radius: 32,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: item.type == 'pdf'
                            ? failure != null
                                  ? failureDock()
                                  : MediaQuery.textScalerOf(context).scale(13) >
                                        20
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: Text(
                                            hasMatches
                                                ? matchPosition
                                                : 'Read at your pace',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            SketchButton(
                                              Sketch.back,
                                              label: 'Previous match',
                                              onPressed: !hasMatches
                                                  ? null
                                                  : () => nextMatch(-1),
                                            ),
                                            Expanded(
                                              child: PressScale(
                                                child: TextButton(
                                                  onPressed: total == 0
                                                      ? null
                                                      : jump,
                                                  child: Text(
                                                    total == 0
                                                        ? 'Opening…'
                                                        : '$page / $total',
                                                    textAlign: TextAlign.center,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SketchButton(
                                              Sketch.arrow,
                                              label: 'Next match',
                                              onPressed: !hasMatches
                                                  ? null
                                                  : () => nextMatch(1),
                                            ),
                                          ],
                                        ),
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        SketchButton(
                                          Sketch.back,
                                          label: 'Previous match',
                                          onPressed: !hasMatches
                                              ? null
                                              : () => nextMatch(-1),
                                        ),
                                        Expanded(
                                          child: Text(
                                            hasMatches
                                                ? matchPosition
                                                : 'Read at your pace',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        SketchButton(
                                          Sketch.arrow,
                                          label: 'Next match',
                                          onPressed: !hasMatches
                                              ? null
                                              : () => nextMatch(1),
                                        ),
                                        PressScale(
                                          child: TextButton(
                                            onPressed: total == 0 ? null : jump,
                                            child: Text(
                                              total == 0
                                                  ? 'Opening…'
                                                  : '$page / $total',
                                            ),
                                          ),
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
                                      child: const Text('View extracted text'),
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
      onPressed: () => store.updateItem(item.id, {
        'favorite': item.favorite ? 1 : 0,
        'favorited': item.data['favorited'],
      }),
    ),
  );
}

Future<void> materialActions(
  BuildContext context,
  LibraryStore store,
  LibraryIndexer indexer,
  MaterialItem item, {
  VoidCallback? onDeleted,
  VoidCallback? onChrome,
  VoidCallback? onZoom,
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
                if (onChrome != null)
                  ('controls', 'Hide reader controls', Sketch.more),
                if (onZoom != null) ('zoom', 'Zoom / Fit page', Sketch.search),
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
      case 'controls':
        onChrome?.call();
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
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                  ),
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

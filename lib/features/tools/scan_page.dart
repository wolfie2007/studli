import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../core/platform_bridge.dart';
import '../../ui/design.dart';
import '../../ui/subject_forms.dart';
import 'scan_document.dart';
import 'tool_surfaces.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, this.store});
  final LibraryStore? store;
  @override
  State<ScanPage> createState() => _ScanPageState();
}

enum _Phase {
  recovery,
  ready,
  capture,
  share,
  export,
  filing,
  discard,
  naming,
  filtering,
}

enum _Failure { recovery, capture, export, discard, filing, naming, filtering }

class _ScanPageState extends State<ScanPage> with WidgetsBindingObserver {
  ScanDocument? result;
  PdfDocumentRefFile? document;
  _Phase phase = _Phase.recovery;
  _Failure? failureOrigin;
  bool confirming = false;
  String? error;
  String? errorCode;
  bool previewRetrying = false;
  bool get busy => phase != _Phase.ready || confirming;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    recover();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) recover();
  }

  void clearError() {
    error = null;
    errorCode = null;
    failureOrigin = null;
  }

  void failed(Object failure, _Failure origin) {
    error = failure is PlatformException
        ? failure.message ?? 'Could not finish; try again.'
        : failure is FormatException
        ? failure.message
        : readableError(failure);
    errorCode = failure is PlatformException ? failure.code : null;
    failureOrigin = origin;
  }

  void accept(Map<String, dynamic>? scan) {
    final next = scan == null ? null : ScanDocument.fromMap(scan);
    if (next?.path != result?.path) {
      document = next == null ? null : PdfDocumentRefFile(next.path);
      if (document != null) unawaited(_loadPreview(document!));
    }
    // A native receipt without a title must not reset a session rename on resume.
    result = next != null && next.path == result?.path && scan?['title'] == null
        ? next.named(result!.title)
        : next;
  }

  // A filter can replace the viewer before its file has finished opening.
  // Keep a temporary owner so a late native document is disposed correctly.
  Future<void> _loadPreview(PdfDocumentRefFile ref) async {
    final loading = ref.resolveListenable();
    final release = loading.addListener(() {});
    try {
      await loading.load();
    } catch (error, stack) {
      loading.setError(error, stack);
    } finally {
      release();
    }
  }

  Future<void> recover() async {
    if (phase != _Phase.ready && phase != _Phase.recovery) return;
    setState(() => phase = _Phase.recovery);
    try {
      final scan = await PlatformBridge.latestScan();
      if (!mounted) return;
      setState(() {
        accept(scan);
        if (failureOrigin == _Failure.recovery) clearError();
      });
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.recovery));
    } finally {
      if (mounted) setState(() => phase = _Phase.ready);
    }
  }

  Future<bool> confirmDiscard({bool replace = false}) async {
    if (busy) return false;
    setState(() => confirming = true);
    try {
      return await studliDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(replace ? 'Replace scan?' : 'Discard scan?'),
              content: const Text(
                'Share or save this PDF first if you need a copy.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep scan'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(replace ? 'Replace scan' : 'Discard scan'),
                ),
              ],
            ),
          ) ??
          false;
    } finally {
      if (mounted) setState(() => confirming = false);
    }
  }

  Future<void> scan() async {
    if (busy) return;
    final path = result?.path;
    if (path != null && !await confirmDiscard(replace: true)) return;
    if (!mounted || busy || result?.path != path) return;
    setState(() {
      phase = _Phase.capture;
      clearError();
    });
    try {
      final scan = await PlatformBridge.scanDocument();
      if (mounted && scan != null) setState(() => accept(scan));
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.capture));
    } finally {
      if (mounted) setState(() => phase = _Phase.ready);
    }
  }

  Future<void> export({required bool share}) async {
    if (busy || result == null) return;
    final scan = result!;
    setState(() {
      phase = share ? _Phase.share : _Phase.export;
      clearError();
    });
    try {
      if (share) {
        await PlatformBridge.share(scan.path, scan.filename, 'application/pdf');
      } else {
        final saved = await PlatformBridge.savePdf(scan.path, scan.filename);
        if (saved && mounted) feedback(context, 'PDF saved.');
      }
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.export));
    } finally {
      if (mounted) setState(() => phase = _Phase.ready);
    }
  }

  Future<void> discard() async {
    if (busy || result == null) return;
    final path = result!.path;
    if (!await confirmDiscard() || !mounted || busy || result?.path != path) {
      return;
    }
    setState(() {
      phase = _Phase.discard;
      clearError();
    });
    try {
      await PlatformBridge.discardScan(path);
      if (mounted) {
        setState(() {
          accept(null);
          clearError();
        });
      }
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.discard));
    } finally {
      if (mounted) setState(() => phase = _Phase.ready);
    }
  }

  Future<void> rename() async {
    if (busy || result == null) return;
    final scan = result!;
    final controller = TextEditingController(text: scan.title);
    String? validation;
    setState(() => confirming = true);
    String? name;
    try {
      name = await sheet<String>(
        context,
        StatefulBuilder(
          builder: (context, update) => Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sheetHeader(context, 'Rename scan'),
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLength: 72,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Document title',
                    errorText: validation,
                    errorMaxLines: 3,
                    counterText: '',
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    try {
                      Navigator.pop(
                        context,
                        validateScanTitle(controller.text),
                      );
                    } on FormatException catch (failure) {
                      update(() => validation = failure.message);
                    }
                  },
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    try {
                      Navigator.pop(
                        context,
                        validateScanTitle(controller.text),
                      );
                    } on FormatException catch (failure) {
                      update(() => validation = failure.message);
                    }
                  },
                  child: const Text('Save title'),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      controller.dispose();
      if (mounted) setState(() => confirming = false);
    }
    if (!mounted || name == null || result?.path != scan.path) return;
    setState(() {
      phase = _Phase.naming;
      clearError();
    });
    try {
      await PlatformBridge.nameScan(scan.path, name);
      if (mounted) setState(() => result = scan.named(name!));
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.naming));
    } finally {
      if (mounted) setState(() => phase = _Phase.ready);
    }
  }

  Future<void> fileInSubject() async {
    final store = widget.store;
    if (store == null || busy || result == null) return;
    final scan = result!;
    setState(() => confirming = true);
    String? subject;
    try {
      subject = await pickSubject(context, store);
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.filing));
    } finally {
      if (mounted) setState(() => confirming = false);
    }
    if (!mounted || subject == null || result?.path != scan.path) return;
    setState(() {
      phase = _Phase.filing;
      clearError();
    });
    try {
      await saveScanToSubject(store, scan, subject);
      if (mounted) feedback(context, 'Saved to subject.');
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.filing));
    } finally {
      if (mounted) setState(() => phase = _Phase.ready);
    }
  }

  Future<void> updateServices() async {
    try {
      await PlatformBridge.scannerSettings();
    } catch (failure) {
      if (mounted) feedback(context, readableError(failure));
    }
  }

  Future<void> options() async {
    if (busy) return;
    final action = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, result == null ? 'Scan help' : 'Scan actions'),
          if (result != null) ...[
            ListTile(
              leading: const AppIcon(AppIcons.edit),
              title: const Text('Rename scan'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const AppIcon(AppIcons.add),
              title: const Text('New scan'),
              onTap: () => Navigator.pop(context, 'scan'),
            ),
            ListTile(
              leading: const AppIcon(AppIcons.delete),
              title: const Text('Discard scan'),
              onTap: () => Navigator.pop(context, 'discard'),
            ),
          ],
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Compare B&W with Original before saving faint handwriting.',
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'rename':
        await rename();
      case 'scan':
        await scan();
      case 'discard':
        await discard();
    }
  }

  Future<void> retryPreview() async {
    final ref = document;
    if (previewRetrying || ref == null) return;
    final listenable = ref.resolveListenable();
    final release = listenable.addListener(() {});
    setState(() => previewRetrying = true);
    try {
      await listenable.load(forceReload: true);
    } catch (failure) {
      if (mounted && identical(document, ref)) {
        setState(() => failed(failure, _Failure.recovery));
      }
    } finally {
      release();
      if (mounted) setState(() => previewRetrying = false);
    }
  }

  Future<void> applyFilter(String mode) async {
    if (busy || result == null || result!.filter == mode) return;
    final current = result!;
    setState(() {
      phase = _Phase.filtering;
      clearError();
    });
    try {
      final scan = await PlatformBridge.filterScan(current.path, mode);
      if (scan == null) {
        throw const FormatException('The filter returned no PDF; try again.');
      }
      if (mounted) {
        setState(() {
          accept({...scan, if (scan['title'] == null) 'title': current.title});
        });
      }
    } catch (failure) {
      if (mounted) setState(() => failed(failure, _Failure.filtering));
    } finally {
      if (mounted) setState(() => phase = _Phase.ready);
    }
  }

  String get status => switch (phase) {
    _Phase.recovery => 'Opening scan…',
    _Phase.capture => 'Scanning…',
    _Phase.share => 'Sharing PDF…',
    _Phase.export => 'Saving PDF…',
    _Phase.filing => 'Saving to subject…',
    _Phase.discard => 'Discarding scan…',
    _Phase.naming => 'Saving title…',
    _Phase.filtering => 'Applying filter…',
    _Phase.ready => '',
  };
  Widget _notice() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (phase != _Phase.ready) ...[
        Semantics(liveRegion: true, child: Text(status)),
        const SizedBox(height: 8),
        const LinearProgressIndicator(),
        const SizedBox(height: 12),
      ],
      if (error != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        if (errorCode == 'services')
          TextButton(
            onPressed: busy ? null : updateServices,
            child: const Text('Update Play services'),
          ),
        if (failureOrigin == _Failure.recovery)
          TextButton(
            onPressed: busy ? null : recover,
            child: const Text('Retry recovery'),
          ),
        const SizedBox(height: 12),
      ],
    ],
  );
  Widget _exportControls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: ToolModes(
          labels: const ['Original', 'B&W'],
          selected: result?.filter == 'bw' ? 1 : 0,
          onChanged: busy
              ? null
              : (index) => applyFilter(index == 0 ? 'original' : 'bw'),
        ),
      ),
      const SizedBox(height: 8),
      _notice(),
      if (widget.store != null) ...[
        PressScale(
          child: FilledButton(
            onPressed: busy ? null : fileInSubject,
            child: const Text('Save to subject'),
          ),
        ),
        const SizedBox(height: 8),
      ],
      Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          OutlinedButton(
            onPressed: busy ? null : () => export(share: false),
            child: const Text('Save PDF'),
          ),
          OutlinedButton(
            onPressed: busy ? null : () => export(share: true),
            child: const Text('Share PDF'),
          ),
        ],
      ),
    ],
  );

  Widget _exportDock() => SafeArea(
    top: false,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .45,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        child: _exportControls(),
      ),
    ),
  );

  Widget _identity(ScanDocument scan) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          onPressed: busy ? null : rename,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  scan.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: 8),
              const AppIcon(AppIcons.edit, size: 20),
            ],
          ),
        ),
        Wrap(
          spacing: 16,
          alignment: WrapAlignment.center,
          children: [
            Text(countLabel(scan.pages, 'page')),
            Text(
              scan.bytes < 1024 * 1024
                  ? '${(scan.bytes / 1024).ceil()} KB'
                  : '${(scan.bytes / (1024 * 1024)).toStringAsFixed(1)} MB',
            ),
          ],
        ),
      ],
    ),
  );

  Widget _preview(ScanDocument scan) => PdfViewer(
    document!,
    key: ValueKey(scan.path),
    params: PdfViewerParams(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      pageDropShadow: null,
      errorBannerBuilder: (context, failure, stack, doc) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ToolPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Preview unavailable; save the PDF or scan again.'),
                TextButton(
                  onPressed: busy || previewRetrying ? null : retryPreview,
                  child: const Text('Retry preview'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scan = result;
    final size = MediaQuery.sizeOf(context);
    final sideBySide = size.width > size.height && size.height < 500;
    return PopScope(
      canPop: phase == _Phase.ready || phase == _Phase.recovery,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Scan to PDF'),
          actions: [
            AppIconButton(
              icon: scan == null ? AppIcons.about : AppIcons.more,
              semanticLabel: scan == null ? 'Scan help' : 'Scan actions',
              onPressed: busy ? null : options,
            ),
          ],
        ),
        bottomNavigationBar: scan == null || sideBySide ? null : _exportDock(),
        body: scan != null && document != null
            ? SafeArea(
                bottom: sideBySide,
                child: sideBySide
                    ? Row(
                        children: [
                          SizedBox(
                            width: (size.width * .4).clamp(220.0, 320.0),
                            child: SingleChildScrollView(
                              child: Column(
                                children: [
                                  _identity(scan),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      16,
                                    ),
                                    child: _exportControls(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(child: _preview(scan)),
                        ],
                      )
                    : Column(
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: size.height * .22,
                            ),
                            child: SingleChildScrollView(
                              child: _identity(scan),
                            ),
                          ),
                          Expanded(child: _preview(scan)),
                        ],
                      ),
              )
            : ToolStage(
                center: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ExcludeSemantics(
                      child: Center(
                        child: CustomPaint(
                          size: const Size(96, 112),
                          painter: _ScanMotif(colors.onSurface),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    _notice(),
                    PressScale(
                      child: FilledButton(
                        onPressed: busy || errorCode == 'unsupported'
                            ? null
                            : this.scan,
                        child: const Text('Scan pages'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'First use may download scanner components.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _ScanMotif extends CustomPainter {
  const _ScanMotif(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.6;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(17, 10, 62, 88),
        const Radius.circular(5),
      ),
      pen,
    );
    for (final y in [34.0, 46.0, 58.0, 70.0]) {
      canvas.drawLine(Offset(29, y), Offset(y == 70 ? 53 : 67, y), pen);
    }
    final brackets = Path()
      ..moveTo(10, 24)
      ..lineTo(5, 24)
      ..lineTo(5, 5)
      ..lineTo(25, 5)
      ..moveTo(71, 5)
      ..lineTo(91, 5)
      ..lineTo(91, 24)
      ..lineTo(86, 24)
      ..moveTo(5, 86)
      ..lineTo(5, 105)
      ..lineTo(25, 105)
      ..moveTo(71, 105)
      ..lineTo(91, 105)
      ..lineTo(91, 86);
    canvas.drawPath(brackets, pen);
  }

  @override
  bool shouldRepaint(_ScanMotif oldDelegate) => color != oldDelegate.color;
}

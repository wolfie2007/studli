// Desktop widget renders supplement tests; they do not certify Android motion,
// capture screens, FLAG_SECURE or platform dialogs. No emulator is contacted.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/tools/bill_roulette_page.dart';
import 'package:study_library/features/tools/imposter_game_page.dart';
import 'package:study_library/features/tools/scan_page.dart';
import 'package:study_library/features/tools/tools_page.dart';
import 'package:study_library/ui/design.dart';

class _Store extends LibraryStore {
  _Store() : super(Directory.systemTemp, factory: databaseFactoryFfiNoIsolate);
  @override
  Future<void> setSettings(
    Map<String, Object?> patch, {
    bool notify = true,
  }) async {
    settings.addAll(patch);
  }
}

void main() {
  testWidgets('render tool states with real fonts and adaptive viewports', (
    tester,
  ) async {
    for (final family in ['Satoshi', 'CabinetGrotesk']) {
      final loader = FontLoader(
        family == 'Satoshi' ? family : 'Cabinet Grotesk',
      );
      for (final weight
          in family == 'Satoshi' ? [400, 500, 700] : [500, 700, 800]) {
        loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
      }
      await loader.load();
    }
    final pdf = File('build/spinner-scan/preview-document.pdf');
    await tester.runAsync(() async {
      Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
      await pdfrxFlutterInitialize();
      const content =
          'BT /F1 24 Tf 36 340 Td (Waves and optics) Tj 0 -40 Td /F1 12 Tf (Lecture notes - 03) Tj ET';
      final objects = [
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>',
        '<< /Length ${content.length} >>\nstream\n$content\nendstream',
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
      ];
      final data = StringBuffer('%PDF-1.4\n');
      final offsets = <int>[0];
      for (final (i, object) in objects.indexed) {
        offsets.add(data.length);
        data.write('${i + 1} 0 obj\n$object\nendobj\n');
      }
      final xref = data.length;
      data.write('xref\n0 6\n0000000000 65535 f \n');
      for (final offset in offsets.skip(1)) {
        data.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
      }
      data.write('trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF');
      await pdf.parent.create(recursive: true);
      await pdf.writeAsString(data.toString());
    });
    var showScan = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          PlatformBridge.channel,
          (call) async => call.method == 'latestScan' && showScan
              ? {
                  'path': pdf.absolute.path,
                  'pages': 1,
                  'bytes': pdf.lengthSync(),
                  'title':
                      'Physics — Waves, interference and optics from the afternoon lecture',
                }
              : null,
        );
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformBridge.channel, null);
    });
    final key = GlobalKey();
    for (final (name, size, scale, brightness) in [
      ('light', const Size(390, 844), 1.0, Brightness.light),
      ('dark', const Size(390, 844), 1.0, Brightness.dark),
      ('narrow-130', const Size(320, 700), 1.3, Brightness.light),
      ('narrow-200', const Size(320, 700), 2.0, Brightness.dark),
      ('short-200', const Size(640, 360), 2.0, Brightness.light),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final store = _Store();
      Future<void> mount(Widget page) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          MaterialApp(
            theme: libraryTheme(brightness),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: RepaintBoundary(
                  key: key,
                  child: MotionScope(haptics: false, child: page),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<void> capture(String state) async {
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: '$name-$state');
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final output = File('build/spinner-scan/previews/$name-$state.png');
          await output.parent.create(recursive: true);
          await output.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await mount(Scaffold(body: ToolsPage(store: store)));
      await capture('hub');
      await mount(BillRoulettePage(random: Random(1)));
      await capture('roulette');
      await tester.tap(find.byKey(const ValueKey('roulette-edit-players')));
      await tester.pumpAndSettle();
      await capture('names');
      await tester.ensureVisible(find.text('Save players'));
      await tester.tap(find.text('Save players'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Spin wheel'));
      await tester.tap(find.text('Spin wheel'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await capture('payer');
      await mount(ScanPage(store: store));
      await capture('scan');
      showScan = true;
      await mount(ScanPage(store: store));
      final loaded = PdfDocumentRefFile(pdf.absolute.path).resolveListenable();
      for (var i = 0; i < 100 && !loaded.loadAttempted; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(loaded.error, isNull);
      expect(loaded.document?.pages, hasLength(1));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 80));
      }
      await capture('preview');
      showScan = false;
      await mount(ImposterGamePage(store: store, random: Random(1)));
      await capture('setup');
      await tester.tap(find.text('Start round'));
      await tester.pump();
      await capture('handoff');
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(find.text('Reveal role'));
        await tester.tap(find.text('Reveal role'));
        await tester.pump();
        if (i == 0) await capture('role');
        await tester.ensureVisible(find.text('Hide & pass'));
        await tester.tap(find.text('Hide & pass'));
        await tester.pump();
      }
      await capture('discussion');
      await tester.ensureVisible(find.text('Choose suspect'));
      await tester.tap(find.text('Choose suspect'));
      await tester.pump();
      await capture('suspects');
      await tester.ensureVisible(find.byKey(const ValueKey('suspect-1')));
      await tester.tap(find.byKey(const ValueKey('suspect-1')));
      await tester.pump();
      await tester.ensureVisible(find.text('Reveal result'));
      await tester.tap(find.text('Reveal result'));
      await tester.pump();
      await capture('result');
    }
  });
}

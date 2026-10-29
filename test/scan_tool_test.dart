import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/tools/scan_page.dart';
import 'package:study_library/ui/design.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  Future<Object?> Function(MethodCall)? respond;

  setUp(() {
    calls.clear();
    respond = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, (call) async {
          calls.add(call);
          return respond?.call(call);
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, null);
  });

  Future<void> mount(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(320, 640),
            textScaler: TextScaler.linear(textScale),
          ),
          child: const MotionScope(haptics: false, child: ScanPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  test('scanner bridge preserves success, cancellation and recovery', () async {
    final receipt = {
      'path': '/private/tool-scans/scan-abc.pdf',
      'pages': 3,
      'bytes': 42,
    };
    respond = (call) async => switch (call.method) {
      'scanDocument' || 'latestScan' => receipt,
      _ => null,
    };
    expect(await PlatformBridge.scanDocument(), receipt);
    expect(await PlatformBridge.latestScan(), receipt);
    respond = (_) async => null;
    expect(await PlatformBridge.scanDocument(), isNull);
    await PlatformBridge.discardScan(receipt['path']! as String);
    expect(calls.last.arguments, {'path': receipt['path']});
  });

  test(
    'PDF save and share have explicit MIME; cancellation remains false',
    () async {
      respond = (call) async => call.method == 'save' ? false : null;
      expect(await PlatformBridge.savePdf('/scan.pdf', 'Scan.pdf'), isFalse);
      expect(calls.last.arguments, {
        'path': '/scan.pdf',
        'name': 'Scan.pdf',
        'mime': 'application/pdf',
      });
      await PlatformBridge.share('/scan.pdf', 'Scan.pdf', 'application/pdf');
      expect(calls.last.method, 'share');
      expect((calls.last.arguments as Map)['mime'], 'application/pdf');
      await PlatformBridge.save('/backup.zip', 'Backup.zip');
      expect((calls.last.arguments as Map).containsKey('mime'), isFalse);
      await PlatformBridge.saveImage('/image.png', 'Image.png');
      expect((calls.last.arguments as Map)['image'], isTrue);
    },
  );

  testWidgets('cancelled capture returns to usable entry, not a fake scan', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.text('Scan pages'));
    await tester.pump();
    await tester.pump();
    expect(calls.where((call) => call.method == 'scanDocument'), hasLength(1));
    expect(find.text('Share PDF'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Scan pages'))
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'repeated taps launch one scanner and Back waits for native result',
    (tester) async {
      final native = Completer<Object?>();
      respond = (call) =>
          call.method == 'scanDocument' ? native.future : Future.value(null);
      await mount(tester);
      await tester.tap(find.text('Scan pages'));
      await tester.pump();
      await tester.tap(find.text('Scan pages'));
      await tester.pump();
      expect(
        calls.where((call) => call.method == 'scanDocument'),
        hasLength(1),
      );
      expect(
        tester
            .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
            .canPop,
        isFalse,
      );
      native.complete(null);
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
            .canPop,
        isTrue,
      );
    },
  );

  testWidgets(
    'result survives cancelled/failed exports and a cancelled replacement',
    (tester) async {
      late Directory temporary;
      late File pdf;
      late File bwPdf;
      await tester.runAsync(() async {
        Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
        await pdfrxFlutterInitialize();
        temporary = await Directory.systemTemp.createTemp('studli-scan-result');
        pdf = File('${temporary.path}/scan-test.pdf');
        final data = StringBuffer('%PDF-1.4\n');
        final offsets = <int>[0];
        final objects = [
          '<< /Type /Catalog /Pages 2 0 R >>',
          '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
          '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << >> /Contents 4 0 R >>',
          '<< /Length 0 >>\nstream\n\nendstream',
        ];
        for (var i = 0; i < objects.length; i++) {
          offsets.add(data.length);
          data.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
        }
        final xref = data.length;
        data.write('xref\n0 5\n0000000000 65535 f \n');
        for (final offset in offsets.skip(1)) {
          data.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
        }
        data.write(
          'trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF',
        );
        await pdf.writeAsString(data.toString());
        bwPdf = await pdf.copy('${temporary.path}/scan-filtered.pdf');
      });
      final receipt = {'path': pdf.path, 'pages': 1, 'bytes': pdf.lengthSync()};
      var failShare = false;
      var failFilter = true;
      respond = (call) async {
        if (call.method == 'latestScan') return receipt;
        if (call.method == 'save') return false;
        if (call.method == 'filterScan') {
          if (failFilter) {
            throw PlatformException(
              code: 'filter',
              message: 'Filter failed; original kept.',
            );
          }
          final mode = (call.arguments as Map)['filter'];
          return {
            ...receipt,
            'path': mode == 'bw' ? bwPdf.path : pdf.path,
            'filter': mode,
          };
        }
        if (call.method == 'share' && failShare) {
          throw PlatformException(
            code: 'share',
            message: 'No app could share this PDF; try saving it.',
          );
        }
        return null;
      };
      await mount(tester);
      final loaded = PdfDocumentRefFile(pdf.path).resolveListenable();
      // The viewer starts loading inside the test clock. Alternate real IO
      // and frames; awaiting its lock inside runAsync would strand that clock.
      for (var i = 0; i < 100 && !loaded.loadAttempted; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(loaded.error, isNull);
      expect(loaded.document?.pages, hasLength(1));
      expect(
        tester.widget<PdfViewer>(find.byType(PdfViewer)).params.pageDropShadow,
        isNull,
      );
      await tester.tap(find.bySemanticsLabel('Scan actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename scan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Lecture 4.PDF');
      await tester.tap(find.text('Save title'));
      await tester.pumpAndSettle();
      expect(calls.lastWhere((call) => call.method == 'nameScan').arguments, {
        'path': pdf.path,
        'title': 'Lecture 4',
      });
      expect(find.text('Lecture 4'), findsOneWidget);
      await tester.ensureVisible(find.text('Save PDF'));
      await tester.tap(find.text('Save PDF'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Share PDF'), findsOneWidget);
      expect(find.text('1 page'), findsOneWidget);
      expect(
        (calls.lastWhere((call) => call.method == 'save').arguments
            as Map)['name'],
        'Lecture 4.pdf',
      );
      await tester.ensureVisible(find.text('B&W'));
      await tester.tap(find.text('B&W'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Filter failed; original kept.'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Original'))
            .selected,
        isTrue,
      );
      failFilter = false;
      await tester.tap(find.text('B&W'));
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'B&W'))
            .selected,
        isTrue,
      );
      expect(find.text('Lecture 4'), findsOneWidget);
      failShare = true;
      await tester.ensureVisible(find.text('Share PDF'));
      await tester.tap(find.text('Share PDF'));
      await tester.pump();
      await tester.pump();
      expect(
        find.text('No app could share this PDF; try saving it.'),
        findsOneWidget,
      );
      expect(find.text('Save PDF'), findsOneWidget);
      expect(
        (calls.lastWhere((call) => call.method == 'share').arguments
            as Map)['path'],
        bwPdf.path,
      );
      await tester.ensureVisible(find.text('Original'));
      await tester.tap(find.text('Original'));
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Original'))
            .selected,
        isTrue,
      );
      expect(
        (calls.lastWhere((call) => call.method == 'filterScan').arguments
            as Map)['path'],
        bwPdf.path,
      );
      await tester.tap(find.bySemanticsLabel('Scan actions'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('New scan'));
      await tester.tap(find.text('New scan'));
      await tester.pumpAndSettle();
      expect(find.text('Replace scan?'), findsOneWidget);
      await tester.tap(find.text('Keep scan'));
      await tester.pumpAndSettle();
      expect(calls.where((call) => call.method == 'scanDocument'), isEmpty);
      expect(pdf.existsSync(), isTrue);
      // Exercise two overlapping user actions before the confirmation rebuild.
      final dynamic state = tester.state(find.byType(ScanPage));
      final Future<void> firstAttempt = state.scan();
      final Future<void> secondAttempt = state.scan();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Keep scan'));
      await tester.pumpAndSettle();
      await Future.wait([firstAttempt, secondAttempt]);
      expect(calls.where((call) => call.method == 'scanDocument'), isEmpty);
      await tester.pumpWidget(const SizedBox());
      for (var attempt = 0; attempt < 40; attempt++) {
        var removed = false;
        await tester.runAsync(() async {
          try {
            await temporary.delete(recursive: true);
            removed = true;
          } on PathAccessException {
            if (attempt == 39) rethrow;
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        if (removed) break;
        await tester.pump(const Duration(milliseconds: 25));
      }
    },
  );

  for (final code in ['unsupported', 'download', 'services']) {
    testWidgets('$code is actionable at 320 dp and 2x text', (tester) async {
      respond = (call) async {
        if (call.method == 'scanDocument') {
          throw PlatformException(
            code: code,
            message:
                'Scanner unavailable; retry after updating Google components.',
          );
        }
        return null;
      };
      await mount(tester, textScale: 2);
      await tester.tap(find.text('Scan pages'));
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'Scanner unavailable; retry after updating Google components.',
        ),
        findsOneWidget,
      );
      expect(find.text('Share PDF'), findsNothing);
      expect(
        find.text('Update Play services'),
        code == 'services' ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

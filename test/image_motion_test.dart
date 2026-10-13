import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/motion_image_viewer.dart';

class _ImageStore extends LibraryStore {
  final File image;
  _ImageStore(this.image)
    : super(image.parent, factory: databaseFactoryFfiNoIsolate);
  @override
  File fileFor(String id) => image;
}

void main() {
  testWidgets(
    'Fit-only image paging, interruptible settle and spring double tap',
    (tester) async {
      late Directory directory;
      late File image;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp(
          'studli-image-motion',
        );
        final recorder = ui.PictureRecorder();
        Canvas(
          recorder,
        ).drawRect(const Rect.fromLTWH(0, 0, 80, 120), Paint()..color = accent);
        final picture = recorder.endRecording();
        final bitmap = await picture.toImage(80, 120);
        final data = await bitmap.toByteData(format: ui.ImageByteFormat.png);
        image = await File(
          '${directory.path}/image.png',
        ).writeAsBytes(data!.buffer.asUint8List());
        bitmap.dispose();
        picture.dispose();
      });
      final transform = TransformationController();
      final peers = List.generate(
        3,
        (i) => MaterialItem({
          'id': '$i',
          'fileId': '$i',
          'subjectId': 'subject',
          'title': 'Screenshot $i',
          'type': 'image',
          'added': i,
        }),
      );
      var selected = '0', dismissals = 0;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() async {
        transform.dispose();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        await tester.runAsync(() => directory.delete(recursive: true));
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Scaffold(
            body: MotionImageViewer(
              store: _ImageStore(image),
              item: peers.first,
              peers: peers,
              controller: transform,
              onChanged: (item) => selected = item.id,
              onDismiss: () => dismissals++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      const center = Offset(210, 350);
      Future<void> doubleTap() async {
        await tester.tapAt(center);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(center);
        await tester.pumpAndSettle();
      }

      await doubleTap();
      expect(transform.value.getMaxScaleOnAxis(), closeTo(2, .01));
      await tester.dragFrom(center, const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(selected, '0', reason: 'Zoomed drags must pan, never page.');
      await doubleTap();
      expect(transform.value.getMaxScaleOnAxis(), closeTo(1, .01));
      await tester.flingFrom(center, const Offset(-100, 0), 1500);
      await tester.pumpAndSettle();
      expect(selected, '1');
      expect(find.text('2 / 3'), findsOneWidget);
      await tester.flingFrom(center, const Offset(-100, 0), 1500);
      await tester.pump(const Duration(milliseconds: 35));
      await tester.flingFrom(center, const Offset(170, 0), 1800);
      await tester.pumpAndSettle();
      expect(
        selected,
        '0',
        reason: 'Regrabbing must cancel the pending commit.',
      );
      await tester.dragFrom(center, const Offset(0, 220));
      await tester.pumpAndSettle();
      expect(dismissals, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

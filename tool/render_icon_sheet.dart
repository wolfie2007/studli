import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/ui/app_icon.dart';

void main() {
  testWidgets(
    'Render the complete Studli icon family at native and enlarged sizes',
    (tester) async {
      final key = GlobalKey();
      final font = FontLoader('Satoshi')
        ..addFont(rootBundle.load('assets/fonts/Satoshi-400.ttf'));
      await font.load();
      const columns = 8;
      final rows = (AppIcons.values.length / columns).ceil();
      tester.view.physicalSize = Size(1120, rows * 116);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: const Color(0xfffffefc),
              child: GridView.count(
                crossAxisCount: columns,
                childAspectRatio: 140 / 116,
                children: [
                  for (final icon in AppIcons.values)
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon(icon, color: const Color(0xff191817)),
                        const SizedBox(height: 14),
                        Text(
                          icon.name,
                          style: const TextStyle(
                            fontSize: 12,
                            fontFamily: 'Satoshi',
                      decoration: TextDecoration.none,
                            color: Color(0xff6f6c65),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final entry in {'24px': 1.0, '4x': 4.0}.entries) {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: entry.value);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'studli-icons/contact-sheet-${entry.key}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

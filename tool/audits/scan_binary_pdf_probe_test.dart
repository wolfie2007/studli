import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

// Run after DocumentInkTest generates its JVM fixture. This independent PDFium
// parse/render check verifies the handwritten streaming PDF, not just its text.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'native binary PDF decodes with correct page sizes and black/white ink',
    () async {
      Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
      await pdfrxFlutterInitialize();
      final source = File('D:/SDK/java-temp/studli-bw-synthetic.pdf');
      expect(
        await source.exists(),
        isTrue,
        reason: 'Run native DocumentInkTest first.',
      );
      final document = await PdfDocument.openFile(source.path);
      try {
        expect(document.pages, hasLength(2));
        expect(document.pages[0].width, 400);
        expect(document.pages[0].height, 200);
        expect(document.pages[1].width, 200);
        expect(document.pages[1].height, 400);
        final raster = await document.pages.first.render();
        expect(raster, isNotNull);
        try {
          final image = await raster!.createImage();
          try {
            final pixels = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            int channel(int x, int y, int c) =>
                pixels.getUint8((y * image.width + x) * 4 + c);
            for (var c = 0; c < 3; c++) {
              expect(channel(55, 100, c), 0);
              expect(channel(200, 100, c), 255);
            }
            expect(channel(55, 100, 3), 255);
            expect(channel(200, 100, 3), 255);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await File(
              'build/spinner-scan/binary-pdf-render.png',
            ).writeAsBytes(png!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        } finally {
          raster?.dispose();
        }
      } finally {
        await document.dispose();
      }
    },
  );
}

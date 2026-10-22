import 'dart:io';
import 'dart:ui' as ui;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:path/path.dart' as p;

class PageExtractionResult {
  final String text, source;
  final String? errorCode;
  final bool retryable;
  const PageExtractionResult(
    this.text, {
    this.source = 'embedded',
    this.errorCode,
    this.retryable = true,
  });
  bool get succeeded => errorCode == null;
}

abstract interface class ExtractionEngine {
  Future<int> pageCount();
  Future<PageExtractionResult> extract(int page);
  Future<void> close();
}

/// Owns documents it opens and borrows reader documents. OCR is currently Latin.
class NativePdfExtractionEngine implements ExtractionEngine {
  final File file;
  final Directory temporary;
  final PdfDocument? borrowed;
  PdfDocument? _document;
  TextRecognizer? _recognizer;
  NativePdfExtractionEngine(this.file, this.temporary, {this.borrowed});
  Future<PdfDocument> _open() async {
    if (_document != null) return _document!;
    if (borrowed == null) await pdfrxFlutterInitialize();
    return _document = borrowed ?? await PdfDocument.openFile(file.path);
  }

  @override
  Future<int> pageCount() async => (await _open()).pages.length;
  @override
  Future<PageExtractionResult> extract(int number) async {
    var text = '';
    try {
      final page = (await _open()).pages[number - 1];
      text = (await page.loadText())?.fullText ?? '';
      if (text.trim().length >= 20) return PageExtractionResult(text);
      final largest = page.width > page.height ? page.width : page.height;
      if (!largest.isFinite || largest <= 0) {
        throw const FormatException('Invalid page dimensions');
      }
      final rendered = await page.render(
        fullWidth: page.width * 1600 / largest,
        fullHeight: page.height * 1600 / largest,
      );
      if (rendered == null) throw StateError('No rendered page');
      ui.Image? image;
      File? staged;
      try {
        image = await rendered.createImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('Page encoding failed');
        await temporary.create(recursive: true);
        staged = File(p.join(temporary.path, 'page-$number.png'));
        await staged.writeAsBytes(bytes.buffer.asUint8List());
        final recognizer = _recognizer ??= TextRecognizer(
          script: TextRecognitionScript.latin,
        );
        final ocr = (await recognizer.processImage(
          InputImage.fromFilePath(staged.path),
        )).text;
        return ocr.trim().length > text.trim().length
            ? PageExtractionResult(ocr, source: 'ocr')
            : PageExtractionResult(text);
      } finally {
        image?.dispose();
        rendered.dispose();
        if (staged != null && await staged.exists()) await staged.delete();
      }
    } catch (error) {
      return PageExtractionResult(
        text,
        errorCode: error.runtimeType.toString(),
      );
    }
  }

  @override
  Future<void> close() async {
    try {
      if (borrowed == null) await _document?.dispose();
    } finally {
      await _recognizer?.close();
      if (await temporary.exists()) await temporary.delete();
    }
  }
}

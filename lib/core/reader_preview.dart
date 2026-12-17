import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';

typedef PreviewKey = (
  String generation,
  String item,
  String file,
  String hash,
  int page,
);

/// One page per library. Intrinsic rotation is part of the PDF content hash.
class ReaderPreview {
  PreviewKey? _key;
  ui.Image? _image;
  Timer? _idle;
  PdfPageRenderCancellationToken? _token;
  Object? _owner;

  ui.Image? read(PreviewKey key) => key == _key ? _image?.clone() : null;

  void cancel(Object owner) {
    if (_owner != owner) return;
    _idle?.cancel();
    _token?.cancel();
    _token = null;
    _owner = null;
  }

  void clear() {
    if (_owner case final owner?) cancel(owner);
    _image?.dispose();
    _image = null;
    _key = null;
  }

  void schedule(Object owner, PreviewKey key, PdfDocument document) {
    if (_owner case final previous?) cancel(previous);
    if (document.isEncrypted || key.$4.isEmpty || key == _key) return;
    _owner = owner;
    _idle = Timer(const Duration(milliseconds: 900), () async {
      try {
        final page = document.pages[key.$5 - 1];
        if (!page.isLoaded || page.width <= 0 || page.height <= 0) return;
        final scale = 768 / math.max(page.width, page.height);
        final token = _token = page.createCancellationToken();
        final pixels = await page.render(
          fullWidth: page.width * scale,
          fullHeight: page.height * scale,
          backgroundColor: 0xffffffff,
          cancellationToken: token,
        );
        if (pixels == null) return;
        try {
          if (_token != token) return;
          final image = await pixels.createImage();
          if (_token != token) {
            image.dispose();
            return;
          }
          _image?.dispose();
          _image = image;
          _key = key;
        } finally {
          pixels.dispose();
        }
      } catch (_) {
        // A closed document or failed raster must leave the reader usable.
      }
    });
  }
}

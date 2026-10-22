import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:sqflite/sqflite.dart';

import 'library_store.dart';
import 'models.dart';
import 'extraction_engine.dart';

class LibraryIndexer with WidgetsBindingObserver {
  final LibraryStore store;
  final ExtractionEngine Function(MaterialItem item, File file)?
  extractionFactory;
  bool running = false, paused = false, closed = false;
  bool startupDeferred;
  Future<void>? _runFuture;
  Future<void>? _shutdownFuture;
  void releaseStartup() {
    startupDeferred = false;
    kick();
  }

  final jobs = <String>{};
  final ValueNotifier<Object?> terminalError = ValueNotifier<Object?>(null);
  Timer? progressNotification;
  final ValueNotifier<int> progressNotifier = ValueNotifier<int>(0);

  /// Rows waiting for their completion notice. The progress value is
  /// throttled, but every item must still hear about its own finish (L5).
  final _pendingNotifications = <String>{};

  void notifyProgress([String? materialId]) {
    if (materialId != null) _pendingNotifications.add(materialId);
    progressNotification ??= Timer(const Duration(milliseconds: 300), () {
      progressNotification = null;
      if (closed) {
        _pendingNotifications.clear();
        return;
      }
      progressNotifier.value++;
      for (final id in _pendingNotifications) {
        store.notifyItemChanged(id);
      }
      _pendingNotifications.clear();
    });
  }

  LibraryIndexer(
    this.store, {
    this.startupDeferred = false,
    this.extractionFactory,
  }) {
    WidgetsBinding.instance.addObserver(this);
    store.addListener(kick);
  }
  void close() {
    if (closed) return;
    closed = true;
    progressNotification?.cancel();
    progressNotifier.dispose();
    store.removeListener(kick);
    WidgetsBinding.instance.removeObserver(this);
  }

  Future<void> shutdown() => _shutdownFuture ??= _shutdown();
  Future<void> _shutdown() async {
    close();
    await _runFuture;
    while (jobs.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    terminalError.dispose();
  }

  @override
  void didChangeAccessibilityFeatures() {}

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    if (!paused) kick();
  }

  void kick() {
    if (!running && !paused && !closed && !startupDeferred) {
      terminalError.value = null;
      _runFuture = _run();
      unawaited(_runFuture);
    }
  }

  Future<void> retry(String id) async {
    await store.lock.synchronized(() async {
      await store.db.update(
        'materials',
        {'state': 'queued'},
        where: 'id=? AND deletedUntil IS NULL',
        whereArgs: [id],
      );
    });
    store.notifyItemChanged(id);
    if (!closed) progressNotifier.value++;
    kick();
  }

  /// Puts every failed item back on the queue (L3/X7).
  ///
  /// A failed item will never finish on its own, so the user needs one clear
  /// way to try again instead of a per-item hunt.
  Future<int> retryFailed() async {
    final count = await store.requeueFailed();
    if (count > 0) {
      progressNotifier.value++;
      kick();
    }
    return count;
  }

  Future<void> _run() async {
    running = true;
    try {
      while (!paused && !closed) {
        final rows = await store.db.query(
          'materials',
          where: "state='queued' AND deletedUntil IS NULL",
          orderBy: 'size,added DESC',
          limit: 1,
        );
        if (rows.isEmpty) break;
        final item = MaterialItem(rows.first);
        if (jobs.contains(item.id)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          continue;
        }
        jobs.add(item.id);
        final generation = store.generation.path;
        try {
          await _index(item, generation);
        } on _Canceled {
          /* Deleted/replaced materials must not receive stale jobs. */
        } catch (_) {
          await _state(item, generation, {'state': 'failed'});
        } finally {
          jobs.remove(item.id);
        }
      }
    } catch (error) {
      if (!closed) terminalError.value = error;
    } finally {
      running = false;
    }
  }

  Future<void> _state(
    MaterialItem item,
    String generation,
    DataRow changes,
  ) async => store.lock.synchronized(() async {
    if (closed) return;
    final id = item.id;
    final current = await store.item(id);
    if (store.generation.path != generation ||
        current == null ||
        current.fileId != item.fileId ||
        current.data['revision'] != item.data['revision']) {
      return;
    }
    await store.db.update(
      'materials',
      changes,
      where: 'id=? AND deletedUntil IS NULL',
      whereArgs: [id],
    );
    store.notifyItemChanged(id);
    progressNotifier.value++;
  });
  Future<void> _page(
    MaterialItem item,
    String generation,
    int page,
    String text, {
    String status = 'success',
    String? errorCode,
    String source = 'embedded',
    bool retryable = true,
  }) async => store.lock.synchronized(() async {
    if (closed) throw _Canceled();
    final id = item.id;
    final current = await store.item(id);
    if (store.generation.path != generation ||
        current == null ||
        current.fileId != item.fileId ||
        current.data['revision'] != item.data['revision']) {
      throw _Canceled();
    }
    await store.db.transaction((tx) async {
      final previous = await tx.query(
        'page_extractions',
        where: 'materialId=? AND page=?',
        whereArgs: [id, page],
      );
      await tx.insert('page_extractions', {
        'materialId': id,
        'page': page,
        'status': status,
        'errorCode': errorCode,
        'attempt': previous.isEmpty
            ? 1
            : (previous.first['attempt'] as int) + 1,
        'source': source,
        'revision': item.data['revision'],
        'retryable': retryable ? 1 : 0,
        'indexVersion': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await tx.insert('pages', {
        'materialId': id,
        'page': page,
        'text': text,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await tx.delete(
        'tokens',
        where: 'materialId=? AND page=?',
        whereArgs: [id, page],
      );
      final batch = tx.batch();
      for (final token in words(text).toSet()) {
        batch.insert('tokens', {
          'token': token,
          'materialId': id,
          'page': page,
          'field': 'content',
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult: true);
      final count = Sqflite.firstIntValue(
        await tx.rawQuery('SELECT COUNT(*) FROM pages WHERE materialId=?', [
          id,
        ]),
      );
      await tx.update(
        'materials',
        {'indexed': count},
        where: 'id=?',
        whereArgs: [id],
      );
    });
    notifyProgress(id);
  });
  Future<String> _ocr(String path, TextRecognizer recognizer) async =>
      (await recognizer.processImage(InputImage.fromFilePath(path))).text;
  Future<void> indexOpened(MaterialItem item, PdfDocument opened) async {
    if (closed || jobs.contains(item.id)) return;
    jobs.add(item.id);
    try {
      await _index(item, store.generation.path, opened: opened);
    } on _Canceled {
      /* Reading stopped or the copy changed. */
    } catch (_) {
      await _state(item, store.generation.path, {'state': 'failed'});
    } finally {
      jobs.remove(item.id);
    }
  }

  Future<void> _index(
    MaterialItem item,
    String generation, {
    PdfDocument? opened,
  }) async {
    if (closed) throw _Canceled();
    final file = store.fileFor(item.fileId!);
    if (!await file.exists()) {
      throw const FileSystemException('Missing original');
    }
    await _state(item, generation, {'state': 'indexing'});
    TextRecognizer? recognizer;
    Future<String> recognize(String path) => _ocr(
      path,
      recognizer ??= TextRecognizer(script: TextRecognitionScript.latin),
    );
    try {
      if (item.type == 'image' && extractionFactory == null) {
        await _state(item, generation, {'total': 1});
        final temp = await resizedImage(
          file,
          '${item.id}-${uuid.v4()}',
          store.root.path,
        );
        late String text;
        try {
          text = await recognize(temp.path);
        } catch (error) {
          await _page(
            item,
            generation,
            1,
            '',
            status: 'failed',
            source: 'ocr',
            errorCode: error.runtimeType.toString(),
          );
          rethrow;
        } finally {
          if (await temp.exists()) await temp.delete();
        }
        await _page(item, generation, 1, text);
        await _state(item, generation, {
          'state': text.trim().isEmpty ? 'unreadable' : 'complete',
        });
        return;
      }
      final engine =
          extractionFactory?.call(item, file) ??
          NativePdfExtractionEngine(
            file,
            Directory(
              p.join(store.root.path, 'temporary', 'index-${uuid.v4()}'),
            ),
            borrowed: opened,
          );
      try {
        final total = await engine.pageCount();
        if (total < 1) {
          throw const FormatException('This document has no pages.');
        }
        await _state(item, generation, {'total': total});
        for (var number = 1; number <= total; number++) {
          if (paused || closed) {
            await _state(item, generation, {'state': 'queued'});
            throw _Canceled();
          }
          if (store.generation.path != generation ||
              await store.item(item.id) == null) {
            throw _Canceled();
          }
          final existing = await store.db.query(
            'page_extractions',
            where:
                "materialId=? AND page=? AND status='success' AND revision=? AND indexVersion=1",
            whereArgs: [item.id, number, item.data['revision']],
          );
          if (existing.isNotEmpty) continue;
          PageExtractionResult result;
          try {
            result = await engine.extract(number);
          } catch (error) {
            result = PageExtractionResult(
              '',
              errorCode: error.runtimeType.toString(),
            );
          }
          await _page(
            item,
            generation,
            number,
            result.text,
            status: result.succeeded ? 'success' : 'failed',
            errorCode: result.errorCode,
            source: result.source,
            retryable: result.retryable,
          );
          await Future<void>.delayed(const Duration(milliseconds: 12));
        }
        final readable =
            Sqflite.firstIntValue(
              await store.db.rawQuery(
                'SELECT COUNT(*) FROM pages WHERE materialId=? AND length(trim(text))>0',
                [item.id],
              ),
            ) ??
            0;
        final failures =
            Sqflite.firstIntValue(
              await store.db.rawQuery(
                "SELECT COUNT(*) FROM page_extractions WHERE materialId=? AND status='failed'",
                [item.id],
              ),
            ) ??
            0;
        await _state(item, generation, {
          'state': failures > 0
              ? 'failed'
              : readable == 0
              ? 'unreadable'
              : readable == total
              ? 'complete'
              : 'partial',
        });
      } finally {
        await engine.close();
      }
    } finally {
      await recognizer?.close();
    }
  }
}

class _Canceled implements Exception {}

Future<File> resizedImage(File original, String id, String root) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(original.path);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final largest = descriptor.width > descriptor.height
        ? descriptor.width
        : descriptor.height;
    final scale = largest > 2000 ? 2000 / largest : 1.0;
    codec = await descriptor.instantiateCodec(
      targetWidth: (descriptor.width * scale).round().clamp(1, 2000),
      targetHeight: (descriptor.height * scale).round().clamp(1, 2000),
    );
    image = (await codec.getNextFrame()).image;
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) {
      throw const FormatException('Image text could not be read.');
    }
    final directory = Directory(p.join(root, 'temporary'));
    await directory.create(recursive: true);
    return await File(
      p.join(directory.path, 'image-ocr-$id.png'),
    ).writeAsBytes(bytes.buffer.asUint8List());
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

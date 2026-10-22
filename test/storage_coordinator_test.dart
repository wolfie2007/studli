import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/storage_coordinator.dart';

void independentWriter(List<Object> args) async {
  final root = Directory(args[0] as String);
  final port = args[1] as SendPort;
  try {
    sqfliteFfiInit();
    port.send('started');
    await StorageCoordinator(
      root,
      () => null,
      factory: databaseFactoryFfi,
    ).synchronized(() async {
      await File('${root.path}/worker-committed').writeAsString('committed');
    });
    port.send('committed');
  } catch (error) {
    port.send('error:$error');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
    'separate isolate cannot enter held SQLite publication ownership',
    () async {
      final root = await Directory.systemTemp.createTemp('studli-cross-owner-');
      final coordinator = StorageCoordinator(
        root,
        () => null,
        factory: databaseFactoryFfi,
      );
      final held = Completer<void>(), release = Completer<void>();
      final holding = coordinator.synchronized(() async {
        held.complete();
        await release.future;
      });
      final port = ReceivePort();
      final messages = StreamIterator(port);
      try {
        await held.future;
        await Isolate.spawn(independentWriter, [root.path, port.sendPort]);
        expect(await messages.moveNext(), isTrue);
        expect(messages.current, 'started');
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(await File('${root.path}/worker-committed').exists(), isFalse);
        release.complete();
        await holding;
        expect(
          await messages.moveNext().timeout(const Duration(seconds: 15)),
          isTrue,
        );
        expect(messages.current, 'committed');
      } finally {
        if (!release.isCompleted) release.complete();
        await holding;
        await messages.cancel();
        port.close();
        await root.delete(recursive: true);
      }
    },
  );
}

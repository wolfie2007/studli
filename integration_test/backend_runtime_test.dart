import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/timetable/timetable_reminders.dart';
import 'package:workmanager/workmanager.dart';

/// Run only on a disposable AVD. This deliberately uses the real worker engine.
@pragma('vm:entry-point')
void backendRuntimeDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    final report = File(input!['report'] as String);
    LibraryStore? store;
    try {
      final free = await PlatformBridge.freeSpace(input['root'] as String);
      if (free <= 0) throw StateError('Free-space bridge returned no capacity');
      store = LibraryStore(Directory(input['root'] as String));
      await store.initialize();
      await refreshTimetableReminders(store, refreshWidgets: true);
      final now = DateTime.now().millisecondsSinceEpoch;
      await PlatformBridge.timetableReminders(
        enabled: true,
        leadMinutes: 1,
        reminders: [
          {'id': 'headless-delivery', 'at': now + 15000,
            'start': now + 75000, 'end': now + 180000,
            'title': 'Headless reminder', 'room': 'Lab', 'lead': 1},
        ],
      );
      await report.writeAsString(jsonEncode({'ok': true, 'free': free}));
      return true;
    } catch (error, stack) {
      await report.writeAsString(jsonEncode({'ok': false, 'error': '$error', 'stack': '$stack'}));
      return false;
    } finally {
      await store?.close();
    }
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('real headless engine schedules reminders and reads disk capacity', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Backend runtime checks'))));
    final support = await getApplicationSupportDirectory();
    final root = await Directory('${support.path}/backend-runtime-fixture').create();
    final report = File('${support.path}/backend-runtime-result.json');
    if (await report.exists()) await report.delete();
    await Workmanager().initialize(backendRuntimeDispatcher);
    await Workmanager().registerOneOffTask(
      'studli.runtime.verification', 'studli.runtime.verification',
      inputData: {'root': root.path, 'report': report.path},
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
    final deadline = DateTime.now().add(const Duration(minutes: 2));
    while (!await report.exists() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pump();
    }
    expect(await report.exists(), isTrue, reason: 'Headless WorkManager did not produce a result');
    final result = jsonDecode(await report.readAsString()) as Map;
    expect(result['ok'], isTrue, reason: '${result['error']}');
    expect(result['free'], greaterThan(0));
  });
}

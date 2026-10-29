// Isolated Android journey. Google responses are fixtures; this does not prove
// live OAuth or Google's Office rendering fidelity. Never uses normal app data.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/classroom_controller.dart';
import 'package:study_library/features/classroom_sync/classroom_sync_page.dart';
import 'package:study_library/features/classroom_sync/sync_service.dart';
import 'package:study_library/ui/design.dart';
import '../tool/gcr_preview_data.dart';

class OfficeInventory extends DemoClassroom {
  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) async => [
    for (final record in [
      (
        'slides',
        'Cell diagrams.pptx',
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      ),
      (
        'reading',
        'Lab preparation.docx',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ),
    ])
      RemoteAttachment(
        remoteFileId: record.$1,
        courseId: courseId,
        sourceItemId: 'post',
        sourceKind: 'Material',
        title: record.$2,
        mimeType: record.$3,
        md5Checksum: 'office-source-${record.$1}',
        size: 99999,
        modifiedTime: DateTime.utc(2026, 10, 25),
      ),
  ];
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Office review, save and offline PDF journey', (tester) async {
    const label = String.fromEnvironment(
      'OFFICE_QA_LABEL',
      defaultValue: 'normal',
    );
    const scaleText = String.fromEnvironment(
      'OFFICE_QA_SCALE',
      defaultValue: '1.0',
    );
    final support = await getApplicationSupportDirectory();
    final directory = await Directory(
      '${support.path}/office-qa-${DateTime.now().microsecondsSinceEpoch}',
    ).create();
    final store = LibraryStore(directory);
    await store.initialize();
    final indexer = LibraryIndexer(store, startupDeferred: true)..paused = true;
    await seedClassroomDemo(store);
    final controller = ClassroomSyncController(
      store,
      session: DemoSession(),
      serviceFactory: (store, client) => ClassroomSyncService(
        store: store,
        classroom: OfficeInventory(),
        drive: DemoDrive(delay: Duration.zero),
      ),
    );
    await controller.load();
    Future<void> settle() async {
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(double.parse(scaleText))),
          child: child!,
        ),
        home: ClassroomSyncPage(
          store: store,
          controller: controller,
          indexer: indexer,
        ),
      ),
    );
    await settle();
    await tester.ensureVisible(find.text('Biology').first);
    await tester.tap(find.text('Biology').first);
    await settle();
    await tester.ensureVisible(find.text('Review new files'));
    await tester.tap(find.text('Review new files'));
    await settle();
    for (var i = 0; i < 100 && controller.busy; i++) {
      await settle();
    }
    expect(find.text('Save 2 files'), findsOneWidget);
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    await binding.takeScreenshot('office-$label-review');
    await tester.scrollUntilVisible(
      find.text('Lab preparation.docx'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await settle();
    expect(find.text('Lab preparation.docx'), findsOneWidget);
    await binding.takeScreenshot('office-$label-review-files');
    await tester.tap(find.text('Save 2 files'));
    await settle();
    for (var i = 0; i < 100 && find.text('Done').evaluate().isEmpty; i++) {
      await settle();
    }
    expect(find.text('Done'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('2 files saved.'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await settle();
    expect(find.text('2 files saved.'), findsOneWidget);
    await binding.takeScreenshot('office-$label-saved');
    final rows = await controller.repository.details(courseId: 'biology');
    expect(
      rows.where(
        (r) =>
            ['slides', 'reading'].contains(r['remoteFileId']) &&
            r['status'] == 'done',
      ),
      hasLength(2),
    );
    final materials = await store.materials();
    for (final title in ['Cell diagrams.pptx', 'Lab preparation.docx']) {
      final material = materials.firstWhere((m) => m.title == title);
      expect(material.type, 'pdf');
      expect(await store.fileFor(material.fileId!).exists(), isTrue);
    }
    await tester.tap(find.text('Done'));
    await settle();
    await binding.takeScreenshot('office-$label-course');
    await tester.scrollUntilVisible(
      find.text('Cell diagrams.pptx'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Cell diagrams.pptx'));
    await settle();
    expect(find.byType(PdfViewer), findsOneWidget);
    await binding.takeScreenshot('office-$label-reader');
    await tester.pageBack();
    await settle();
    controller.stop();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await controller.shutdownComplete;
    await indexer.shutdown();
    await store.close();
    await directory.delete(recursive: true);
  });
}

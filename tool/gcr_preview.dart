// Build only with -PstudliGcrQa=true / isolated .gcrqa package. No production mocks.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/features/classroom_sync/classroom_sync_page.dart';
import 'package:study_library/ui/design.dart';
import 'gcr_preview_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      theme: libraryTheme(Brightness.light),
      darkTheme: libraryTheme(Brightness.dark),
      debugShowCheckedModeBanner: false,
      home: FutureBuilder<Widget>(
        future: preview(),
        builder: (context, snapshot) =>
            snapshot.data ??
            Scaffold(
              body: Center(
                child: snapshot.hasError
                    ? Text('${snapshot.error}')
                    : const CircularProgressIndicator(),
              ),
            ),
      ),
    ),
  );
}

Future<Widget> preview() async {
  final support = await getApplicationSupportDirectory();
  // This separate directory also protects normal storage if mis-launched locally.
  final store = LibraryStore(Directory('${support.path}/gcr-preview'));
  await store.initialize();
  await seedClassroomDemo(store);
  final controller = demoController(store);
  return ClassroomSyncPage(store: store, controller: controller);
}

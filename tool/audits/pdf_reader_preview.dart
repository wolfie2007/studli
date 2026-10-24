// Native preview without a test binding, so Android display metrics stay live.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/reader_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final store = LibraryStore(
    Directory('${support.path}/pdf-reader-verification'),
  );
  await store.initialize();
  final indexer = LibraryIndexer(store)..paused = true;
  final row = (await store.db.query('materials', limit: 1)).first;
  final item = (await store.item(row['id'] as String))!;
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: libraryTheme(Brightness.light),
      darkTheme: libraryTheme(Brightness.dark),
      home: ReaderPage(store: store, indexer: indexer, item: item),
    ),
  );
}

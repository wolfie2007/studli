import 'package:flutter/material.dart';

import '../core/indexer.dart';
import '../core/library_store.dart';
import '../core/models.dart';
import 'design.dart';

class IndexProgressPage extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer? indexer;
  const IndexProgressPage({super.key, required this.store, this.indexer});

  @override
  State<IndexProgressPage> createState() => _IndexProgressPageState();
}

class _IndexProgressPageState extends State<IndexProgressPage> {
  late Listenable signals;
  IndexProgress? data;
  String? error;
  int limit = 50;
  bool refreshing = false, pending = false;

  void listen() {
    signals = Listenable.merge([
      widget.store.subjectsNotifier,
      widget.indexer?.progressNotifier,
      widget.indexer?.terminalError,
    ])..addListener(refresh);
    refresh();
  }

  @override
  void initState() {
    super.initState();
    listen();
  }

  @override
  void didUpdateWidget(IndexProgressPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.indexer != widget.indexer) {
      signals.removeListener(refresh);
      data = null;
      error = null;
      listen();
    }
  }

  @override
  void dispose() {
    signals.removeListener(refresh);
    super.dispose();
  }

  // If progress arrives during a read, one trailing refresh is sufficient.
  Future<void> refresh() async {
    if (refreshing) {
      pending = true;
      return;
    }
    refreshing = true;
    do {
      pending = false;
      final store = widget.store;
      try {
        final next = await store.indexProgress(limit: limit);
        if (mounted && store == widget.store) {
          setState(() {
            data = next;
            error = null;
          });
        }
      } catch (e) {
        if (mounted && store == widget.store) {
          setState(() => error = readableError(e));
        }
      }
    } while (mounted && pending);
    refreshing = false;
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = data;
    final indexer = widget.indexer;
    final files = snapshot?.files ?? const <MaterialItem>[];
    final finished = snapshot != null && snapshot.pending == 0;
    final terminal = indexer?.terminalError.value;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (snapshot != null) ...[
          PageHeading(
            snapshot.done == snapshot.total
                ? 'Ready to search.'
                : finished || terminal != null
                ? 'Some files need attention.'
                : 'Refreshing your search.',
            subtitle:
                '${snapshot.done} of ${countLabel(snapshot.total, 'material')}',
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: TweenAnimationBuilder<double>(
              duration: Motion.time(context, Motion.chrome),
              curve: Motion.easeOut,
              tween: Tween(
                end: snapshot.total == 0 ? 1.0 : snapshot.done / snapshot.total,
              ),
              builder: (context, value, _) =>
                  LinearProgressIndicator(value: value),
            ),
          ),
        ] else if (error == null)
          const Padding(padding: EdgeInsets.all(24), child: DelayedLoader()),
        if (error != null || terminal != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                Text(error ?? 'Indexing stopped: ${readableError(terminal!)}'),
                PressScale(
                  child: TextButton(
                    onPressed: error != null ? refresh : indexer?.kick,
                    child: Text(error != null ? 'Retry' : 'Try indexing again'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Search index')),
      body: ListView.builder(
        itemCount:
            1 + files.length + (files.length < (snapshot?.total ?? 0) ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == 0) return header;
          if (i > files.length) {
            return TextButton(
              onPressed: () {
                limit += 50;
                refresh();
              },
              child: const Text('Show more files'),
            );
          }
          final file = files[i - 1];
          return ListTile(
            key: ValueKey(file.id),
            leading: SketchIcon(file.type == 'pdf' ? Sketch.pdf : Sketch.image),
            title: Text(file.title),
            subtitle: Text(file.coverage),
            trailing: file.state == 'failed' && indexer != null
                ? PressScale(
                    child: TextButton(
                      onPressed: () => indexer.retry(file.id),
                      child: const Text('Retry'),
                    ),
                  )
                : null,
          );
        },
      ),
      bottomNavigationBar: snapshot == null
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: PressScale(
                child: TextButton(
                  onPressed: () {
                    if (!finished) indexer?.paused = true;
                    Navigator.pop(context);
                  },
                  child: Text(finished ? 'Done' : 'Stop indexing'),
                ),
              ),
            ),
    );
  }
}

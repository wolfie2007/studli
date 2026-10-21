import 'package:flutter/material.dart';

import '../core/indexer.dart';
import '../core/library_store.dart';
import '../core/models.dart';
import 'design.dart';
import 'reader_page.dart';

/// The card in the Library header that takes the reader back to the last
/// material they opened.
///
/// Picking up where you stopped is the strongest habit a study app has, and
/// it only works when it is visible (X5). The card names the material and the
/// page, opens the reader exactly there, and can be dismissed.
///
/// The pointer it follows is `continueItem`: the reader keeps it up to date,
/// and only a dismissal clears it. The launch-time pointer (`resumeItem`) is
/// a different thing - it is spent as soon as the reader is closed - so
/// dismissing the card clears both and the app stops reopening that file.
class ContinueCard extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  const ContinueCard({super.key, required this.store, required this.indexer});

  @override
  State<ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<ContinueCard> {
  MaterialItem? item;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(load);
    load();
  }

  @override
  void dispose() {
    widget.store.removeListener(load);
    super.dispose();
  }

  Future<void> load() async {
    final id = widget.store.settings['continueItem'] as String?;
    if (id == null) {
      if (mounted) {
        setState(() {
          item = null;
          loading = false;
        });
      }
      return;
    }
    final found = await widget.store.item(id);
    if (!mounted) return;
    if (found == null) {
      // The material is gone; the pointer should not outlive it.
      await widget.store.setSetting('continueItem', null);
      if (!mounted) return;
    }
    setState(() {
      item = found;
      loading = false;
    });
  }

  Future<void> dismiss() async {
    await widget.store.setSetting('continueItem', null);
    await widget.store.setSetting('resumeItem', null);
  }

  Future<void> open() async {
    final current = item;
    if (current == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReaderPage(
          store: widget.store,
          indexer: widget.indexer,
          item: current,
        ),
      ),
    );
  }

  /// Where the reader stopped, in words.
  String get _where {
    final current = item;
    if (current == null) return '';
    if (current.type == 'pdf' && current.total > 0) {
      final page = current.page.clamp(1, current.total);
      return 'page $page of ${current.total}';
    }
    return switch (current.type) {
      'note' => 'your note',
      'image' => 'your screenshot',
      _ => 'your material',
    };
  }

  @override
  Widget build(BuildContext context) {
    final current = item;
    if (loading || current == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        child: PressScale(
          child: InkWell(
            onTap: open,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              child: Row(
                children: [
                  SketchIcon(
                    switch (current.type) {
                      'pdf' => Sketch.pdf,
                      'image' => Sketch.image,
                      _ => Sketch.note,
                    },
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Continue · ${current.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _where,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  IconButton(
                    onPressed: dismiss,
                    tooltip: 'Hide continue reading',
                    icon: AppIcon(AppIcons.close, size: 20),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

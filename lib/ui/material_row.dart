import 'package:flutter/material.dart';
import '../core/models.dart';
import 'design.dart';
import 'import_page.dart';

class MaterialRow extends StatefulWidget {
  final MaterialItem item;
  final SearchHit? hit;
  final VoidCallback onOpen, onFavorite, onMore;
  final ValueChanged<int>? onPage;
  final bool selected, selectionMode, swipeEnabled;
  final VoidCallback? onMove, onDelete;
  final ValueChanged<Rect>? onOpenFrom;
  final VoidCallback? onSelect;
  const MaterialRow({
    super.key,
    required this.item,
    this.hit,
    required this.onOpen,
    required this.onFavorite,
    required this.onMore,
    this.onPage,
    this.selected = false,
    this.selectionMode = false,
    this.swipeEnabled = false,
    this.onMove,
    this.onDelete,
    this.onOpenFrom,
    this.onSelect,
  });
  @override
  State<MaterialRow> createState() => _MaterialRowState();
}

class _MaterialRowState extends State<MaterialRow> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final item = widget.item, hit = widget.hit;
    final row = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PressScale(
          child: InkWell(
            onTap: () {
              final box = context.findRenderObject() as RenderBox;
              if (widget.onOpenFrom != null && !widget.selectionMode) {
                widget.onOpenFrom!(box.localToGlobal(Offset.zero) & box.size);
              } else {
                widget.onOpen();
              }
            },
            onLongPress: widget.onSelect ?? widget.onMore,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 17, 10, 17),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: Motion.time(context, Motion.base),
                    reverseDuration: Motion.exit,
                    child: widget.selectionMode
                        ? SizedBox(
                            key: const ValueKey('selection'),
                            width: 24,
                            child: PressScale(
                              child: Checkbox(
                                value: widget.selected,
                                onChanged: (_) => widget.onSelect?.call(),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: 15),
                    child: SketchIcon(
                      item.type == 'pdf'
                          ? Sketch.pdf
                          : item.type == 'image'
                          ? Sketch.image
                          : Sketch.note,
                      size: 24,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: SharedElement(
                                tag: 'material:${item.id}',
                                child: Text(
                                  item.title,
                                  maxLines:
                                      MediaQuery.textScalerOf(
                                            context,
                                          ).scale(16.5) >
                                          24
                                      ? null
                                      : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                            ),
                            if (item.syncNew) ...[
                              const SizedBox(width: 8),
                              Semantics(
                                label: 'New from Google Classroom',
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'NEW',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: .5,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.state == 'missing'
                              ? item.coverage
                              : item.type == 'pdf'
                              ? 'PDF · ${item.total > 0 ? '${countLabel(item.total, 'page')} · ' : ''}${formatBytes(item.size)}'
                              : '${item.kind} · ${item.subjectName}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (hit != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            hit.snippet,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.type == 'pdf' &&
                                    hit.source == 'content' &&
                                    hit.pages.isNotEmpty
                                ? 'PDF page ${hit.pages.first}'
                                : 'Matched ${hit.source}',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          if (hit.expanded != null)
                            Text(
                              'Also matching “${hit.expanded}”',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          if (!hit.allTerms) const Text('Matches some words'),
                        ] else if (item.state != 'complete' &&
                            item.type != 'note') ...[
                          const SizedBox(height: 5),
                          Text(
                            item.coverage,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!widget.selectionMode)
                    SizedBox(
                      width: 96,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SketchButton(
                            Sketch.heart,
                            label: item.favorite
                                ? 'Remove ${item.title} from favorites'
                                : 'Add ${item.title} to favorites',
                            filled: item.favorite,
                            onPressed: widget.onFavorite,
                          ),
                          SketchButton(
                            Sketch.more,
                            label: 'Actions for ${item.title}',
                            onPressed: widget.onMore,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (hit != null && hit.pages.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(62, 0, 22, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PressScale(
                  child: TextButton(
                    onPressed: () => setState(() => expanded = !expanded),
                    child: Text(
                      expanded
                          ? 'Hide matching pages'
                          : countLabel(
                              hit.pages.length - 1,
                              'more matching page',
                            ),
                    ),
                  ),
                ),
                if (expanded)
                  Wrap(
                    spacing: 8,
                    children: hit.pages
                        .skip(1)
                        .map(
                          (page) => PressScale(
                            child: OutlinedButton(
                              onPressed: () => widget.onPage?.call(page),
                              child: Text('Page $page'),
                            ),
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 22),
          child: Divider(),
        ),
      ],
    );
    return widget.swipeEnabled && !widget.selectionMode
        ? SwipeActions(
            onFavorite: widget.onFavorite,
            onMove: widget.onMove ?? widget.onMore,
            onDelete: widget.onDelete ?? widget.onMore,
            child: row,
          )
        : row;
  }
}

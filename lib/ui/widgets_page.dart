import 'package:flutter/material.dart';

import 'design.dart';

class WidgetsPage extends StatelessWidget {
  const WidgetsPage({super.key});

  static const _widgets = <({String name, String size, Sketch icon})>[
    (name: 'Exam countdown', size: '2×2', icon: Sketch.calendar),
    (name: 'Next class', size: '4×2', icon: Sketch.clock),
    (name: 'Continue reading', size: '4×1', icon: Sketch.book),
    (name: 'Search & quick add', size: '4×1', icon: Sketch.search),
    (name: 'Favorites shelf', size: '4×2', icon: Sketch.heart),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        const PageHeading('Widgets'),
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Text('Long-press your home screen, then choose Widgets.'),
        ),
        for (final widget in _widgets)
          PressScale(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 4,
              ),
              leading: SketchIcon(widget.icon),
              title: Text(widget.name),
              trailing: Text(
                widget.size,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

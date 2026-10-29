import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';

class WidgetsPage extends StatelessWidget {
  const WidgetsPage({super.key});

  static const _channel = MethodChannel('study_library/platform');
  static const _widgets =
      <({String id, String name, String size, Sketch icon})>[
        (
          id: 'exam',
          name: 'Exam countdown',
          size: '2×2',
          icon: Sketch.calendar,
        ),
        (id: 'class', name: 'Next class', size: '4×2', icon: Sketch.clock),
        (
          id: 'reading',
          name: 'Continue reading',
          size: '4×1',
          icon: Sketch.book,
        ),
        (
          id: 'search',
          name: 'Search & quick add',
          size: '4×1',
          icon: Sketch.search,
        ),
        (
          id: 'favorites',
          name: 'Favorites shelf',
          size: '4×2',
          icon: Sketch.heart,
        ),
      ];

  Future<void> _addWidget(BuildContext context, String id) async {
    var requested = false;
    try {
      requested =
          await _channel.invokeMethod<bool>('pinWidget', {'widget': id}) ??
          false;
    } on PlatformException catch (_) {
      // Show the manual route when the launcher cannot accept a request.
    } on MissingPluginException catch (_) {
      // Other platforms do not provide Android's widget pinning API.
    }
    if (!requested && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open the add prompt. Add it from your home screen’s Widgets menu.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        const PageHeading('Widgets'),
        for (final widget in _widgets)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 4,
            ),
            leading: SketchIcon(widget.icon),
            title: Text(widget.name),
            subtitle: Text(widget.size),
            trailing: TextButton(
              onPressed: () => _addWidget(context, widget.id),
              child: const Text('Add'),
            ),
            onTap: () => _addWidget(context, widget.id),
          ),
      ],
    ),
  );
}

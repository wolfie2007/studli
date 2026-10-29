import 'package:flutter/material.dart';

import '../../ui/design.dart';

/// Tool content keeps a readable measure on tablets, and scrolls on short
/// viewports instead of shrinking controls or the user's text.
class ToolStage extends StatelessWidget {
  const ToolStage({super.key, required this.child, this.center = false});
  final Widget child;
  final bool center;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, bounds) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              minHeight: center
                  ? (bounds.maxHeight - 40).clamp(0, double.infinity)
                  : 0,
            ),
            child: center ? Center(child: child) : child,
          ),
        ),
      ),
    ),
  );
}

class ToolPanel extends StatelessWidget {
  const ToolPanel({
    super.key,
    required this.child,
    this.selected = false,
    this.padding = 20,
  });
  final Widget child;
  final bool selected;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: colors.surfaceContainerHighest,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: selected ? colors.primary : colors.outline),
        ),
        child: Padding(padding: EdgeInsets.all(padding), child: child),
      ),
    );
  }
}

class SeatBadge extends StatelessWidget {
  const SeatBadge(this.number, {super.key, this.selected = false});
  final int number;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: colors.outline),
        ),
        child: Text(
          '$number',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: selected ? colors.onPrimary : colors.onSurface,
          ),
        ),
      ),
    );
  }
}

class ToolModes extends StatelessWidget {
  const ToolModes({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (i, label) in labels.indexed)
        PressScale(
          child: ChoiceChip(
            showCheckmark: false,
            label: Text(label),
            selected: selected == i,
            onSelected: onChanged == null ? null : (_) => onChanged!(i),
          ),
        ),
    ],
  );
}

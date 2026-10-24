import 'package:flutter/material.dart';

import 'design.dart';
import 'note_text_controller.dart';

class NoteToolDock extends StatelessWidget {
  final bool busy;
  final VoidCallback onStyle;
  final VoidCallback onHighlight;
  final VoidCallback onChecklist;
  final VoidCallback onImages;

  const NoteToolDock({
    super.key,
    required this.busy,
    required this.onStyle,
    required this.onHighlight,
    required this.onChecklist,
    required this.onImages,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SizedBox(
      width: constraints.maxWidth,
      child: Wrap(
        alignment: WrapAlignment.spaceEvenly,
        spacing: 4,
        runSpacing: 2,
        children: [
          _ToolButton(
            icon: Sketch.text,
            label: 'Style',
            onPressed: busy ? null : onStyle,
          ),
          _ToolButton(
            icon: Sketch.marker,
            label: 'Highlight',
            onPressed: busy ? null : onHighlight,
          ),
          _ToolButton(
            icon: Sketch.checklist,
            label: 'Checklist',
            onPressed: busy ? null : onChecklist,
          ),
          _ToolButton(
            icon: Sketch.image,
            label: 'Images',
            onPressed: busy ? null : onImages,
          ),
        ],
      ),
    ),
  );
}

class _ToolButton extends StatelessWidget {
  final Sketch icon;
  final String label;
  final VoidCallback? onPressed;
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: PressScale(
          enabled: enabled,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              minimumSize: const Size(64, 54),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SketchIcon(icon, size: 24),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                    color: enabled
                        ? scheme.onSurface
                        : scheme.onSurface.withValues(alpha: .38),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class NoteFormatBar extends StatelessWidget {
  final NoteTextController controller;
  final bool busy;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback onBack;
  final VoidCallback onBold;
  final VoidCallback onUnderline;
  final VoidCallback onHeading;
  final VoidCallback onBody;
  final VoidCallback onBullets;
  final VoidCallback onNumbers;
  final VoidCallback onChecklist;
  final VoidCallback onClear;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  const NoteFormatBar({
    super.key,
    required this.controller,
    required this.busy,
    required this.canUndo,
    required this.canRedo,
    required this.onBack,
    required this.onBold,
    required this.onUnderline,
    required this.onHeading,
    required this.onBody,
    required this.onBullets,
    required this.onNumbers,
    required this.onChecklist,
    required this.onClear,
    required this.onUndo,
    required this.onRedo,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      PressScale(
        child: IconButton(
          tooltip: 'Back to tools',
          onPressed: busy ? null : onBack,
          icon: const SketchIcon(Sketch.back, size: 20),
        ),
      ),
      Container(
        height: 24,
        width: 1,
        color: Theme.of(context).colorScheme.outline.withValues(alpha: .35),
      ),
      const SizedBox(width: 2),
      Expanded(
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final styles = controller.activeStyles;
            final bullets = controller.isPrefixActive('• ');
            final numbers = controller.isPrefixActive('1. ');
            final checklist = controller.isPrefixActive('☐ ');
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    for (final button in [
                      _FormatButton(
                        label: 'Bold',
                        glyph: 'B',
                        active: styles.contains('bold'),
                        glyphStyle: const TextStyle(
                          fontWeight: FontWeight.w800,
                        ),
                        onPressed: busy ? null : onBold,
                      ),
                      _FormatButton(
                        label: 'Underline',
                        glyph: 'U',
                        active: styles.contains('underline'),
                        glyphStyle: const TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        onPressed: busy ? null : onUnderline,
                      ),
                      _FormatButton(
                        label: 'Heading',
                        glyph: 'H',
                        active: styles.contains('heading'),
                        glyphStyle: const TextStyle(
                          fontWeight: FontWeight.w800,
                        ),
                        onPressed: busy ? null : onHeading,
                      ),
                      _FormatButton(
                        label: 'Body',
                        text: 'Aa',
                        glyphStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                        onPressed: busy ? null : onBody,
                      ),
                      _FormatButton(
                        label: 'Bullets',
                        icon: Sketch.bullets,
                        glyphStyle: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                        active: bullets,
                        onPressed: busy ? null : onBullets,
                      ),
                      _FormatButton(
                        label: 'Numbers',
                        icon: Sketch.numbers,
                        glyphStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                        active: numbers,
                        onPressed: busy ? null : onNumbers,
                      ),
                      _FormatButton(
                        label: 'Checklist',
                        icon: Sketch.checklist,
                        active: checklist,
                        onPressed: busy ? null : onChecklist,
                      ),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: button,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: _FormatButton(
                        label: 'Clear formatting',
                        text: 'Clear',
                        onPressed: busy ? null : onClear,
                      ),
                    ),
                    Expanded(
                      child: _FormatButton(
                        label: 'Undo',
                        text: 'Undo',
                        onPressed: busy || !canUndo ? null : onUndo,
                      ),
                    ),
                    Expanded(
                      child: _FormatButton(
                        label: 'Redo',
                        text: 'Redo',
                        onPressed: busy || !canRedo ? null : onRedo,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

class _FormatButton extends StatelessWidget {
  final String label;
  final String? glyph;
  final String? text;
  final Sketch? icon;
  final TextStyle? glyphStyle;
  final bool active;
  final VoidCallback? onPressed;
  const _FormatButton({
    required this.label,
    this.glyph,
    this.text,
    this.icon,
    this.glyphStyle,
    this.active = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      selected: active,
      enabled: enabled,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: PressScale(
          enabled: enabled,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurface,
              backgroundColor: active
                  ? scheme.onSurface.withValues(alpha: .10)
                  : Colors.transparent,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: icon != null
                  ? SketchIcon(
                      icon!,
                      size: 20,
                      color: enabled
                          ? scheme.onSurface
                          : scheme.onSurface.withValues(alpha: .38),
                    )
                  : Text(
                      glyph ?? text!,
                      maxLines: 1,
                      style:
                          (glyphStyle ??
                                  const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ))
                              .copyWith(
                                color: enabled
                                    ? scheme.onSurface
                                    : scheme.onSurface.withValues(alpha: .38),
                              ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

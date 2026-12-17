import 'package:flutter/material.dart';

import 'design.dart';
import 'note_text_controller.dart';

/// The keyboard supplies the vertical animation. Only the dock listens to
/// its insets, keeping the rest of the editor out of those rebuilds.
class NoteDockSurface extends StatelessWidget {
  const NoteDockSurface({
    super.key,
    required this.child,
    required this.onSettled,
  });
  final Widget child;
  final VoidCallback onSettled;

  static Widget _transition(Widget child, Animation<double> animation) =>
      FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          alignment: Alignment.centerLeft,
          scale: Tween(begin: .94, end: 1.0).animate(animation),
          child: child,
        ),
      );

  static Widget _layout(Widget? current, List<Widget> previous) => Stack(
    alignment: AlignmentDirectional.topStart,
    children: [
      for (final old in previous)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ExcludeFocus(
            child: ExcludeSemantics(child: IgnorePointer(child: old)),
          ),
        ),
      ?current,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final duration = Motion.time(context, Motion.fast);
    return TextFieldTapRegion(
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: keyboard > 0 ? 4 : 8,
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: StudliFrost(
                  radius: 30,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: AnimatedSize(
                      alignment: Alignment.bottomCenter,
                      duration: duration,
                      curve: Motion.easeOut,
                      onEnd: onSettled,
                      child: AnimatedSwitcher(
                        duration: duration,
                        reverseDuration: Motion.time(context, Motion.instant),
                        switchInCurve: Motion.easeOut,
                        switchOutCurve: Curves.easeIn,
                        layoutBuilder: _layout,
                        transitionBuilder: _transition,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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
    builder: (context, constraints) {
      final large = MediaQuery.textScalerOf(context).scale(11) > 14;
      final columns = large ? 2 : 4;
      return Wrap(
        runSpacing: 2,
        children: [
          for (final tool in [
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
          ])
            SizedBox(width: constraints.maxWidth / columns, child: tool),
        ],
      );
    },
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
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SketchIcon(icon, size: 24),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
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
  Widget build(BuildContext context) => _FormatSelection(
    controller: controller,
    builder: (context, active) {
      final buttons = [
        PressScale(
          child: IconButton(
            tooltip: 'Back to tools',
            onPressed: busy ? null : onBack,
            icon: const SketchIcon(Sketch.back, size: 20),
          ),
        ),
        _FormatButton(
          label: 'Bold',
          glyph: 'B',
          active: active.bold,
          glyphStyle: const TextStyle(fontWeight: FontWeight.w800),
          onPressed: busy ? null : onBold,
        ),
        _FormatButton(
          label: 'Underline',
          glyph: 'U',
          active: active.underline,
          glyphStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
          ),
          onPressed: busy ? null : onUnderline,
        ),
        _FormatButton(
          label: 'Heading',
          glyph: 'H',
          active: active.heading,
          glyphStyle: const TextStyle(fontWeight: FontWeight.w800),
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
          active: active.prefix == '\u2022 ',
          onPressed: busy ? null : onBullets,
        ),
        _FormatButton(
          label: 'Numbers',
          icon: Sketch.numbers,
          glyphStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
          active: active.prefix == '1. ',
          onPressed: busy ? null : onNumbers,
        ),
        _FormatButton(
          label: 'Checklist',
          icon: Sketch.checklist,
          active: active.prefix == '\u2610 ',
          onPressed: busy ? null : onChecklist,
        ),
        _FormatButton(
          label: 'Clear formatting',
          text: 'Clear',
          onPressed: busy ? null : onClear,
        ),
        _FormatButton(
          label: 'Undo',
          text: 'Undo',
          onPressed: busy || !canUndo ? null : onUndo,
        ),
        _FormatButton(
          label: 'Redo',
          text: 'Redo',
          onPressed: busy || !canRedo ? null : onRedo,
        ),
      ];
      Widget row(Iterable<Widget> items) =>
          Row(children: [for (final item in items) Expanded(child: item)]);
      return LayoutBuilder(
        builder: (context, constraints) {
          final split = constraints.maxWidth >= 384 ? 8 : 6;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              row(buttons.take(split)),
              const SizedBox(height: 2),
              row(buttons.skip(split)),
            ],
          );
        },
      );
    },
  );
}

typedef _Styles = ({bool bold, bool underline, bool heading, String? prefix});

/// Caret movements and composing updates usually leave the controls unchanged.
class _FormatSelection extends StatefulWidget {
  const _FormatSelection({required this.controller, required this.builder});
  final NoteTextController controller;
  final Widget Function(BuildContext, _Styles) builder;

  @override
  State<_FormatSelection> createState() => _FormatSelectionState();
}

class _FormatSelectionState extends State<_FormatSelection> {
  late _Styles styles;
  _Styles read() {
    final active = widget.controller.activeStyles;
    return (
      bold: active.contains('bold'),
      underline: active.contains('underline'),
      heading: active.contains('heading'),
      prefix: widget.controller.activePrefix,
    );
  }

  void update() {
    final next = read();
    if (next != styles) setState(() => styles = next);
  }

  @override
  void initState() {
    super.initState();
    styles = read();
    widget.controller.addListener(update);
  }

  @override
  void didUpdateWidget(_FormatSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(update);
      styles = read();
      widget.controller.addListener(update);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, styles);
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
              minimumSize: const Size(44, 48),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: SpringValue(
              target: active ? 1 : 0,
              spring: Motion.snappy,
              builder: (context, value, velocity, child) =>
                  Transform.scale(scale: 1 + .06 * value, child: child),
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
      ),
    );
  }
}

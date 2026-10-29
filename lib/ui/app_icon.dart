import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'motion.dart';

enum AppIcons {
  about,
  add,
  attach,
  back,
  backup,
  calendar,
  checklist,
  clock,
  close,
  delete,
  deleteBody,
  deleteLid,
  done,
  folder,
  image,
  library,
  libraryActive,
  marker,
  more,
  note,
  open,
  pdf,
  private,
  reminder,
  restore,
  search,
  searchActive,
  settings,
  settingsActive,
  sort,
  star,
  starFilled,
  text,
  theme,
  widgets,
  eye,
  eyeOff,
  arrowsV,
  arrowsH,
  chevronLeft,
  chevronRight,
  minus,
  motion,
  effects,
  haptics,
  person,
  classroom,
  share,
  edit,
  move,
  refresh,
  undo,
  offline,
  checkCircle,
  chevronUp,
  chevronDown,
  bullets,
  numbers,
  copy,
  tools,
  toolsActive,
}

const Map<AppIcons, String> kIconAsset = {
  AppIcons.tools: 'assets/icons/tools.svg',
  AppIcons.toolsActive: 'assets/icons/tools-active.svg',
  AppIcons.about: 'assets/icons/about.svg',
  AppIcons.add: 'assets/icons/add.svg',
  AppIcons.attach: 'assets/icons/attach.svg',
  AppIcons.back: 'assets/icons/back.svg',
  AppIcons.backup: 'assets/icons/backup.svg',
  AppIcons.calendar: 'assets/icons/calendar.svg',
  AppIcons.checklist: 'assets/icons/checklist.svg',
  AppIcons.clock: 'assets/icons/clock.svg',
  AppIcons.close: 'assets/icons/close.svg',
  AppIcons.delete: 'assets/icons/delete.svg',
  AppIcons.deleteBody: 'assets/icons/delete-body.svg',
  AppIcons.deleteLid: 'assets/icons/delete-lid.svg',
  AppIcons.done: 'assets/icons/done.svg',
  AppIcons.folder: 'assets/icons/folder.svg',
  AppIcons.image: 'assets/icons/image.svg',
  AppIcons.library: 'assets/icons/library.svg',
  AppIcons.libraryActive: 'assets/icons/library-active.svg',
  AppIcons.marker: 'assets/icons/marker.svg',
  AppIcons.more: 'assets/icons/more.svg',
  AppIcons.note: 'assets/icons/note.svg',
  AppIcons.open: 'assets/icons/open.svg',
  AppIcons.pdf: 'assets/icons/pdf.svg',
  AppIcons.private: 'assets/icons/private.svg',
  AppIcons.reminder: 'assets/icons/reminder.svg',
  AppIcons.restore: 'assets/icons/restore.svg',
  AppIcons.search: 'assets/icons/search.svg',
  AppIcons.searchActive: 'assets/icons/search-active.svg',
  AppIcons.settings: 'assets/icons/settings.svg',
  AppIcons.settingsActive: 'assets/icons/settings-active.svg',
  AppIcons.sort: 'assets/icons/sort.svg',
  AppIcons.star: 'assets/icons/star.svg',
  AppIcons.starFilled: 'assets/icons/star-filled.svg',
  AppIcons.text: 'assets/icons/text.svg',
  AppIcons.theme: 'assets/icons/theme.svg',
  AppIcons.widgets: 'assets/icons/widgets.svg',
  AppIcons.eye: 'assets/icons/eye.svg',
  AppIcons.eyeOff: 'assets/icons/eye-off.svg',
  AppIcons.arrowsV: 'assets/icons/arrows-v.svg',
  AppIcons.arrowsH: 'assets/icons/arrows-h.svg',
  AppIcons.chevronLeft: 'assets/icons/chevron-left.svg',
  AppIcons.chevronRight: 'assets/icons/chevron-right.svg',
  AppIcons.minus: 'assets/icons/minus.svg',
  AppIcons.motion: 'assets/icons/motion.svg',
  AppIcons.effects: 'assets/icons/effects.svg',
  AppIcons.haptics: 'assets/icons/haptics.svg',
  AppIcons.person: 'assets/icons/person.svg',
  AppIcons.classroom: 'assets/icons/classroom.svg',
  AppIcons.share: 'assets/icons/share.svg',
  AppIcons.edit: 'assets/icons/edit.svg',
  AppIcons.move: 'assets/icons/move.svg',
  AppIcons.refresh: 'assets/icons/refresh.svg',
  AppIcons.undo: 'assets/icons/undo.svg',
  AppIcons.offline: 'assets/icons/offline.svg',
  AppIcons.checkCircle: 'assets/icons/check-circle.svg',
  AppIcons.chevronUp: 'assets/icons/chevron-up.svg',
  AppIcons.chevronDown: 'assets/icons/chevron-down.svg',
  AppIcons.bullets: 'assets/icons/bullets.svg',
  AppIcons.numbers: 'assets/icons/numbers.svg',
  AppIcons.copy: 'assets/icons/copy.svg',
};

bool _allowedIconSize(double size) => size == 20 || size == 24 || size == 28;

class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.mirrorInRtl = false,
  }) : assert(size == 20 || size == 24 || size == 28);

  final AppIcons icon;
  final double size;
  final Color? color;
  final bool mirrorInRtl;

  @override
  Widget build(BuildContext context) {
    assert(_allowedIconSize(size));
    final c =
        color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: SvgPicture.asset(
        kIconAsset[icon]!,
        width: size,
        height: size,
        fit: BoxFit.contain,
        matchTextDirection: mirrorInRtl,
        colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
        excludeFromSemantics: true,
      ),
    );
  }
}

class AppIconButton extends StatefulWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
    this.size = 24,
    this.color,
    this.selected = false,
    this.mirrorInRtl = false,
  }) : assert(size == 20 || size == 24 || size == 28);

  final AppIcons icon;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final double size;
  final Color? color;
  final bool selected;
  final bool mirrorInRtl;

  @override
  State<AppIconButton> createState() => _AppIconButtonState();
}

class _AppIconButtonState extends State<AppIconButton>
    with TickerProviderStateMixin {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;
  late final AnimationController _favorite = AnimationController(
    vsync: this,
    duration: Motion.base,
  );
  late final AnimationController _delete = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
  );

  bool get _reduced => MediaQuery.disableAnimationsOf(context);
  bool get _isFavorite =>
      widget.icon == AppIcons.star || widget.icon == AppIcons.starFilled;

  @override
  void didUpdateWidget(covariant AppIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_reduced && _isFavorite && oldWidget.selected != widget.selected) {
      _favorite.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _favorite.dispose();
    _delete.dispose();
    super.dispose();
  }

  void _down(TapDownDetails _) {
    if (widget.onPressed == null) return;
    setState(() => _pressed = true);
    if (!_reduced && widget.icon == AppIcons.delete) {
      _delete.forward(from: 0);
    }
  }

  void _release() {
    if (_pressed) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final baseColor =
        widget.color ?? IconTheme.of(context).color ?? scheme.onSurface;
    final enabled = widget.onPressed != null;
    final color = !enabled
        ? baseColor.withValues(alpha: baseColor.a * .38)
        : _reduced && _pressed
        ? Color.lerp(baseColor, Theme.of(context).colorScheme.primary, .35)!
        : baseColor;
    final icon = widget.selected && _isFavorite
        ? AppIcons.starFilled
        : widget.icon;

    Widget visual;
    if (widget.icon == AppIcons.delete) {
      visual = _AnimatedDeleteIcon(
        animation: _delete,
        color: color,
        size: widget.size,
        reduced: _reduced,
      );
    } else {
      visual = AnimatedSwitcher(
        duration: _reduced ? Duration.zero : const Duration(milliseconds: 140),
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: AppIcon(
          icon,
          key: ValueKey(icon),
          size: widget.size,
          color: color,
          mirrorInRtl: widget.mirrorInRtl,
        ),
      );
    }

    if (_isFavorite) {
      visual = AnimatedBuilder(
        animation: _favorite,
        child: visual,
        builder: (context, child) {
          final t = _reduced ? 0.0 : _favorite.value;
          final pop = 1 + Motion.heartPop * math.sin(t * math.pi);
          return Transform.scale(scale: pop, child: child);
        },
      );
    }

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: Tooltip(
        message: widget.semanticLabel,
        excludeFromSemantics: true,
        child: PressScale(
          enabled: enabled,
          scale: Motion.pressIcon,
          child: FocusableActionDetector(
            enabled: enabled,
            mouseCursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onShowFocusHighlight: (value) {
              if (mounted && value != _focused) {
                setState(() => _focused = value);
              }
            },
            onShowHoverHighlight: (value) {
              if (mounted && value != _hovered) {
                setState(() => _hovered = value);
              }
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onPressed?.call();
                  return null;
                },
              ),
              ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                onInvoke: (_) {
                  widget.onPressed?.call();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled ? _down : null,
              onTapUp: enabled ? (_) => _release() : null,
              onTapCancel: enabled ? _release : null,
              onTap: widget.onPressed,
              child: ExcludeSemantics(
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AnimatedContainer(
                            duration: Motion.time(context, Motion.fast),
                            curve: Motion.easeOut,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: !enabled
                                  ? Colors.transparent
                                  : _focused
                                  ? scheme.onSurface.withValues(alpha: .08)
                                  : _hovered
                                  ? scheme.onSurface.withValues(alpha: .06)
                                  : Colors.transparent,
                              border: Border.all(
                                color: _focused && enabled
                                    ? scheme.onSurface
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                          visual,
                        ],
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

class _AnimatedDeleteIcon extends StatelessWidget {
  const _AnimatedDeleteIcon({
    required this.animation,
    required this.color,
    required this.size,
    required this.reduced,
  });

  final Animation<double> animation;
  final Color color;
  final double size;
  final bool reduced;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final raw = reduced ? 0.0 : animation.value;
      final openValue = raw < 4 / 11
          ? Curves.easeOutBack.transform((raw * 11 / 4).clamp(0.0, 1.0))
          : raw < 7 / 11
          ? 1.0
          : 1 -
                Curves.easeOutBack.transform(
                  ((raw - 7 / 11) * 11 / 4).clamp(0.0, 1.0),
                );
      final open = openValue.clamp(0.0, 1.0);
      return SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.scale(
              scaleY: 1 - .06 * open,
              alignment: Alignment.bottomCenter,
              child: AppIcon(AppIcons.deleteBody, size: size, color: color),
            ),
            Transform.translate(
              offset: Offset(0, -open),
              child: Transform.rotate(
                angle: -20 * math.pi / 180 * open,
                alignment: const Alignment(-.667, -.442),
                child: AppIcon(AppIcons.deleteLid, size: size, color: color),
              ),
            ),
          ],
        ),
      );
    },
  );
}

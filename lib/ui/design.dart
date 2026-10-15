import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../core/library_store.dart';
import 'app_icon.dart';
import 'motion.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
export 'motion.dart';
export 'app_icon.dart';

const paper = Color(0xfffffefc),
    ink = Color(0xff191817),
    accent = Color(0xffeb603c),
    tint = Color(0xfffbece5);
const warmCharcoal = Color(0xff201f1d);
ImageProvider boundedImage(File file, {int maxEdge = 2400}) => ResizeImage(
  FileImage(file),
  width: maxEdge,
  height: maxEdge,
  policy: ResizeImagePolicy.fit,
);
ThemeData libraryTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final fg = dark ? const Color(0xfff4f1eb) : ink;
  final bg = dark ? warmCharcoal : paper;
  final muted = dark ? const Color(0xffb6b0a5) : const Color(0xff77746f);
  final line = dark ? const Color(0xff45423d) : const Color(0xffe9e7e1);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: fg,
    onPrimary: bg,
    secondary: accent,
    onSecondary: ink,
    error: fg,
    onError: bg,
    surface: bg,
    onSurface: fg,
    onSurfaceVariant: muted,
    outline: line,
    surfaceContainerHighest: dark
        ? const Color(0xff302e2a)
        : const Color(0xfff7f6f2),
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Satoshi',
    scaffoldBackgroundColor: bg,
  );
  TextStyle display(double size) => TextStyle(
    fontFamily: 'Cabinet Grotesk',
    fontWeight: FontWeight.w800,
    fontSize: size,
    height: 1.13,
    letterSpacing: -.016 * size,
    color: fg,
  );
  return base.copyWith(
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const SketchIcon(Sketch.back),
      closeButtonIconBuilder: (_) => const SketchIcon(Sketch.close),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: StudliPageTransitions(),
        TargetPlatform.windows: StudliPageTransitions(),
      },
    ),
    textTheme: base.textTheme.copyWith(
      headlineLarge: display(33),
      headlineMedium: display(31),
      titleLarge: display(26),
      titleMedium: TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 16.5,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 17,
        height: 1.7,
        fontWeight: FontWeight.w400,
        color: fg,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 13,
        height: 1.54,
        fontWeight: FontWeight.w400,
        color: muted,
      ),
      labelLarge: TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: fg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 13,
        color: muted,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: fg),
      ),
      labelStyle: TextStyle(fontSize: 14, color: muted),
      errorStyle: TextStyle(color: fg),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: fg,
        foregroundColor: bg,
        minimumSize: const Size(48, 54),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        textStyle: const TextStyle(
          fontFamily: 'Satoshi',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: fg,
        minimumSize: const Size(48, 52),
        side: BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: fg,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontFamily: 'Satoshi',
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: ink,
      contentTextStyle: TextStyle(
        fontFamily: 'Satoshi',
        color: paper,
        fontSize: 13,
      ),
      actionTextColor: Color(0xffff8a68),
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: bg,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: fg,
      linearTrackColor: line,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: fg,
      textColor: fg,
      subtitleTextStyle: TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 13,
        height: 1.54,
        color: muted,
      ),
    ),
  );
}

class StudliPageTransitions extends PredictiveBackPageTransitionsBuilder {
  const StudliPageTransitions();
  @override
  Duration get transitionDuration => Motion.spatial;
  @override
  Duration get reverseTransitionDuration => Motion.base;
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Motion.reduced(context)) {
      return FadeTransition(
        opacity: animation.drive(CurveTween(curve: Motion.easeOut)),
        child: child,
      );
    }
    return super.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

Duration motionTime(
  BuildContext context,
  LibraryStore store, [
  Duration duration = Motion.base,
]) =>
    MediaQuery.of(context).disableAnimations ||
        MediaQuery.of(context).accessibleNavigation ||
        store.motion == 'reduced'
    ? Duration.zero
    : duration;

enum Sketch {
  book,
  search,
  add,
  heart,
  settings,
  folder,
  pdf,
  image,
  note,
  back,
  close,
  more,
  share,
  edit,
  move,
  trash,
  reorder,
  check,
  backup,
  restore,
  arrow,
  info,
  refresh,
  reminder,
  marker,
  text,
  checklist,
  attach,
  theme,
  private,
}

class SketchIcon extends StatelessWidget {
  final Sketch icon;
  final double size;
  final Color? color;
  final bool filled;
  const SketchIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.filled = false,
  });

  AppIcons? get appIcon => switch (icon) {
    Sketch.book => AppIcons.library,
    Sketch.search => AppIcons.search,
    Sketch.add => AppIcons.add,
    Sketch.heart => filled ? AppIcons.starFilled : AppIcons.star,
    Sketch.settings => AppIcons.settings,
    Sketch.folder => AppIcons.folder,
    Sketch.pdf => AppIcons.pdf,
    Sketch.image => AppIcons.image,
    Sketch.note => AppIcons.note,
    Sketch.back => AppIcons.back,
    Sketch.close => AppIcons.close,
    Sketch.more => AppIcons.more,
    Sketch.share => AppIcons.open,
    Sketch.edit => AppIcons.text,
    Sketch.trash => AppIcons.delete,
    Sketch.reorder => AppIcons.sort,
    Sketch.backup => AppIcons.backup,
    Sketch.restore => AppIcons.restore,
    Sketch.arrow => AppIcons.open,
    Sketch.info => AppIcons.about,
    Sketch.reminder => AppIcons.reminder,
    Sketch.marker => AppIcons.marker,
    Sketch.text => AppIcons.text,
    Sketch.checklist => AppIcons.checklist,
    Sketch.attach => AppIcons.attach,
    Sketch.theme => AppIcons.theme,
    Sketch.private => AppIcons.private,
    Sketch.check || Sketch.move || Sketch.refresh => null,
  };

  @override
  Widget build(BuildContext context) {
    if (icon == Sketch.check) {
      return DrawOn(
        path: SuccessCheck.inkPath,
        size: Size.square(size),
        color:
            color ??
            IconTheme.of(context).color ??
            Theme.of(context).colorScheme.onSurface,
      );
    }
    final fg =
        color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    final mapped = appIcon;
    if (mapped != null) {
      return AppIcon(
        mapped,
        size: size,
        color: fg,
        mirrorInRtl: icon == Sketch.back,
      );
    }
    final legacyAsset = icon == Sketch.move
        ? 'assets/studli/icon-open.svg'
        : 'assets/studli/icon-restore.svg';
    return SizedBox(
      width: size,
      height: size,
      child: SvgPicture.asset(
        legacyAsset,
        width: size,
        height: size,
        theme: SvgTheme(currentColor: fg),
        excludeFromSemantics: true,
      ),
    );
  }
}

class SketchButton extends StatefulWidget {
  final Sketch icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final bool filled;
  const SketchButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onPressed,
    this.color,
    this.filled = false,
  });
  @override
  State<SketchButton> createState() => _SketchButtonState();
}

class _SketchButtonState extends State<SketchButton> {
  @override
  Widget build(BuildContext context) {
    final mapped = SketchIcon(widget.icon, filled: widget.filled).appIcon;
    if (mapped == null) {
      return IconButton(
        tooltip: widget.label,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: widget.onPressed,
        icon: SketchIcon(
          widget.icon,
          color: widget.color,
          filled: widget.filled,
        ),
      );
    }
    return AppIconButton(
      icon: mapped,
      semanticLabel: widget.label,
      onPressed: widget.onPressed == null
          ? null
          : () {
              if (widget.icon != Sketch.heart) {
                Motion.haptic(context, kind: HapticKind.light);
              }
              widget.onPressed!();
            },
      color: widget.color,
      selected: widget.filled,
      mirrorInRtl: widget.icon == Sketch.back,
    );
  }
}

/// A static hand-drawn illustration. No entrance, boil or ink-trace motion.
/// Three illustrations keep a small touch discovery: a tapped mark.
class StoryArt extends StatefulWidget {
  final String asset;
  final double? height;
  const StoryArt(this.asset, {super.key, this.height});

  /// Only these drawings have a touch discovery mark.
  static const doodleAssets = {'screen-01-0', 'screen-18-1', 'screen-20-1'};

  @override
  State<StoryArt> createState() => _StoryArtState();
}

class _StoryArtState extends State<StoryArt>
    with SingleTickerProviderStateMixin {
  late final reaction = AnimationController(
    vsync: this,
    duration: Motion.teaReaction,
  );

  bool get doodles => StoryArt.doodleAssets.contains(widget.asset);

  void tap() {
    if (Motion.reduced(context) || reaction.isAnimating) return;
    reaction.forward(from: 0);
    Motion.haptic(context, kind: HapticKind.light);
  }

  @override
  void dispose() {
    reaction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = ExcludeSemantics(
      child: SvgPicture.asset(
        'assets/studli/${widget.asset}.svg',
        height: widget.height,
        fit: BoxFit.contain,
      ),
    );
    if (!doodles) return art;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tap,
      child: AnimatedBuilder(
        animation: reaction,
        child: art,
        builder: (context, child) => Stack(
          alignment: Alignment.center,
          children: [
            child!,
            if (reaction.isAnimating)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _DoodleReply(
                      widget.asset,
                      reaction.value,
                      Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Touch-only discoveries: About releases a small orange ribbon, Favorites
/// gets a pair of sparkles, and the book empty state gets a pencil scribble.
class _DoodleReply extends CustomPainter {
  final String kind;
  final double t;
  final Color ink;
  _DoodleReply(this.kind, this.t, this.ink);
  static final scribble = Path()
    ..moveTo(16, 75)
    ..quadraticBezierTo(29, 70, 40, 75)
    ..quadraticBezierTo(48, 79, 57, 73)
    ..quadraticBezierTo(63, 70, 70, 73);
  static final ribbon = Path()
    ..moveTo(49, 57)
    ..cubicTo(58, 70, 68, 55, 76, 71)
    ..quadraticBezierTo(81, 80, 86, 73);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final alpha = math.sin(t * math.pi);
    final pen = Paint()
      ..color = ink.withValues(alpha: alpha * .7)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (kind == 'screen-01-0') {
      canvas.drawPath(
        ribbon,
        pen..color = const Color(0xffeb603c).withValues(alpha: alpha),
      );
    } else if (kind == 'screen-20-1') {
      for (final x in [21.0, 78.0]) {
        canvas.drawLine(Offset(x, 22), Offset(x, 27), pen);
        canvas.drawLine(Offset(x - 2.5, 24.5), Offset(x + 2.5, 24.5), pen);
      }
    } else if (kind == 'screen-18-1') {
      canvas.drawPath(scribble, pen);
    }
  }

  @override
  bool shouldRepaint(_DoodleReply old) =>
      t != old.t || ink != old.ink || kind != old.kind;
}

@immutable
class _StudliArtColorMapper extends ColorMapper {
  const _StudliArtColorMapper({
    required this.inkColor,
    required this.surfaceColor,
    required this.neutralColor,
  });

  final Color inkColor;
  final Color surfaceColor;
  final Color neutralColor;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) => switch (color.toARGB32()) {
    0xff111111 => inkColor,
    0xfffffdf9 => surfaceColor,
    0xffe9e7e1 => neutralColor,
    0xffe5472b => const Color(0xffe5472b),
    _ => color,
  };
}

class ThemedStudliArt extends StatelessWidget {
  const ThemedStudliArt(
    this.asset, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
  });

  final String asset;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SvgPicture.asset(
        'assets/studli/$asset.svg',
        width: width,
        height: height,
        fit: fit,
        colorMapper: _StudliArtColorMapper(
          inkColor: scheme.onSurface,
          surfaceColor: scheme.surface,
          neutralColor: scheme.outline,
        ),
      ),
    );
  }
}

class StudyArt extends StatelessWidget {
  const StudyArt({super.key});
  @override
  Widget build(BuildContext context) => const StoryArt('screen-18-1');
}

class PageHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading, trailing;
  const PageHeading(
    this.title, {
    super.key,
    this.subtitle,
    this.leading,
    this.trailing,
  });
  Widget heading(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Text(
      title,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        fontSize:
            constraints.maxWidth < 300 &&
                MediaQuery.textScalerOf(context).scale(31) > 43
            ? 28
            : 31,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
    child:
        MediaQuery.textScalerOf(context).scale(31) > 43 &&
            trailing != null &&
            title.length > 10
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading(context),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      subtitle ?? '',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  trailing!,
                ],
              ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leading != null) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: leading!,
                ),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading(context),
                    if (subtitle != null) ...[
                      const SizedBox(height: 7),
                      Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
  );
}

class SectionLabel extends StatelessWidget {
  final String label;
  final Widget? action;
  const SectionLabel(this.label, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontSize: 14),
          ),
        ),
        ?action,
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  final String title, body;
  final Widget? action;
  final Widget? art;
  final Sketch icon;
  const EmptyState({
    super.key,
    required this.title,
    required this.body,
    this.action,
    this.art,
    this.icon = Sketch.book,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (art != null)
          Center(child: art!)
        else if (icon == Sketch.book)
          const Center(child: StoryArt('screen-18-1', height: 195))
        else if (icon == Sketch.heart)
          const Center(child: StoryArt('screen-20-1', height: 195))
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: SketchIcon(icon, size: 28),
          ),
        const SizedBox(height: 24),
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(
          body,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        if (action != null) ...[
          const SizedBox(height: 24),
          SizedBox(width: double.infinity, child: action!),
        ],
      ],
    ),
  );
}

class SearchEntry extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const SearchEntry(this.label, {super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: PressScale(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                const SketchIcon(Sketch.search, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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

/// The four nav items the bar always shows.
List<GlassTab> _buildNavTabs(bool searchBadge) {
  return [
    GlassTab(
      icon: AppIcon(AppIcons.library),
      activeIcon: AppIcon(AppIcons.libraryActive),
      semanticLabel: 'Library',
    ),
    GlassTab(
      icon: _BadgeIcon(icon: AppIcons.search, badge: searchBadge),
      activeIcon: _BadgeIcon(
        icon: AppIcons.searchActive,
        badge: searchBadge,
        active: true,
      ),
      semanticLabel: 'Search',
    ),
    GlassTab(
      icon: AppIcon(AppIcons.star),
      activeIcon: AppIcon(AppIcons.starFilled),
      semanticLabel: 'Favorites',
    ),
    GlassTab(
      icon: AppIcon(AppIcons.settings),
      activeIcon: AppIcon(AppIcons.settingsActive),
      semanticLabel: 'Settings',
    ),
  ];
}

/// Search-tab icon with an optional notification dot.
/// Uses AnimatedScale + AnimatedOpacity for a spring-quality entrance/exit.
class _BadgeIcon extends StatelessWidget {
  const _BadgeIcon({
    required this.icon,
    required this.badge,
    this.active = false,
  });
  final AppIcons icon;
  final bool badge;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AppIcon(icon),
        PositionedDirectional(
          top: -4,
          end: -4,
          child: AnimatedScale(
            scale: badge ? 1.0 : 0.0,
            duration: badge
                ? const Duration(milliseconds: 300)
                : const Duration(milliseconds: 180),
            curve: badge ? Curves.elasticOut : Curves.easeInBack,
            child: AnimatedOpacity(
              opacity: badge ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 150),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFFFFFFFF)
                      : Theme.of(context).colorScheme.error,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shell-facing wrapper around [GlassTabBar.bottom].
///
/// Visibility is driven by [visible]; the bar slides off-screen when hidden.
/// Keyboard handling is NOT done here — [library_shell.dart] positions this
/// widget above the system keyboard via `MediaQuery.viewInsetsOf`, which means
/// the bar glides above the keyboard as it opens/closes with zero extra code.
class StudliNav extends StatelessWidget {
  const StudliNav({
    super.key,
    required this.selected,
    required this.onSelected,
    this.scrollController,
    this.searchBadge = false,
    this.visible = true,
  });

  final int selected;
  final ValueChanged<int> onSelected;
  final ScrollController? scrollController;
  final bool searchBadge;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 1.5),
          duration: visible
              ? const Duration(milliseconds: 380)
              : const Duration(milliseconds: 260),
          curve: visible
              ? Curves.easeOutQuart
              : Curves.easeInCubic,
          child: SafeArea(
            top: false,
            child: GlassTabBar.bottom(
              selectedIndex: selected.clamp(0, 3),
              onTabSelected: onSelected,

              // ── RENDERER ─────────────────────────────────────────────
              // Force premium path: Impeller 3D renderer with full Snell
              // refraction, Fresnel physics, rimShade, rimLight, edgeAbsorption.
              // On Standard the bar was just a BackdropFilter pill — no bending.
              quality: GlassQuality.premium,

              // ── BAR CAPSULE GLASS ─────────────────────────────────────
              // iOS 27-calibrated settings. rimShade/rimLight are the visible
              // "light bending outline" on the capsule rim. fresnelStrength
              // controls the physics-based edge glow. edgeAbsorption darkens
              // the meniscus rim (Beer-Lambert, gives the 3D lens depth look).
              settings: const LiquidGlassSettings(
                glassColor: Color(0x26FFFFFF),
                refractiveIndex: 1.24,
                chromaticAberration: 0.02,
                blur: 4,
                thickness: 30,
                rimShade: 0.85,
                rimShadeEnds: 0.2,
                rimLight: 0.7,
                edgeAbsorption: 0.04,
                fresnelStrength: 0.9,
                lightIntensity: 0.25,
                saturation: 1.8,
              ),
              // Blend adjacent glass layers organically (works with Impeller).
              blendAmount: 20,
              groupBackdrop: true,
              // Bar tint reacts to content brightness behind it.
              adaptiveBrightness: true,

              // ── INDICATOR BLOB ────────────────────────────────────────
              // Near-symmetric expansion so JellyClipper can stretch
              // horizontally during fast swipes (iOS pill-stretch) and
              // snap to a circle at rest.
              indicatorExpansion: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 7,
              ),
              // 0.28 — subtle capsule-warp at blob edges without distorting
              // the jelly motion shape during fast slides.
              indicatorPinchStrength: 0.28,
              // Indicator has stronger lens depth than the bar.
              indicatorSettings: const LiquidGlassSettings(
                refractiveIndex: 1.28,
                chromaticAberration: 0.05,
                thickness: 28,
                blur: 6,
                rimShade: 1.0,
                rimShadeEnds: 0.2,
                rimLight: 0.9,
                edgeAbsorption: 0.05,
                fresnelStrength: 1.0,
                lightIntensity: 0.15,
              ),

              // ── ICON & INTERACTION ────────────────────────────────────
              magnification: 1.18,
              pressScale: 1.05,
              maskingQuality: MaskingQuality.high,
              interactionBehavior: GlassInteractionBehavior.full,

              // ── GLOW ─────────────────────────────────────────────────
              glowBlurRadius: 24,
              glowSpreadRadius: 4,
              glowOpacity: 0.5,

              tabs: _buildNavTabs(searchBadge),
            ),
          ),
        ),
      ),
    );
  }
}


Future<T?> sheet<T>(BuildContext context, Widget child) async {
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  final controller = MotionController(
    vsync: navigator,
    reduced: Motion.reduced(context),
  );
  final route = ModalBottomSheetRoute<T>(
    transitionAnimationController: controller,
    capturedThemes: InheritedTheme.capture(
      from: context,
      to: navigator.context,
    ),
    barrierLabel: localizations.scrimLabel,
    barrierOnTapHint: localizations.scrimOnTapHint(
      localizations.bottomSheetLabel,
    ),
    modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
    sheetAnimationStyle: AnimationStyle(
      duration: Motion.time(context, Motion.base),
      reverseDuration: Motion.time(context, Motion.exit),
    ),
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxWidth: 640,
      maxHeight: MediaQuery.sizeOf(context).height * .9,
    ),
    builder: (context) => FadeIn(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(child: child),
      ),
    ),
  );
  final result = await navigator.push(route);
  // A popped route can still paint during its exit transition. Callers may
  // release temporary controllers only once its widget subtree is removed.
  await route.completed;
  controller.dispose();
  return result;
}

Future<T?> studliDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => Navigator.of(context).push<T>(
  _StudliDialogRoute<T>(
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: Motion.time(context, Motion.base),
    pageBuilder: (context, a, b) => SafeArea(child: builder(context)),
    transitionBuilder: (context, animation, secondary, child) {
      final fade = animation.drive(CurveTween(curve: Motion.easeOut));
      return FadeTransition(
        opacity: fade,
        child: Motion.reduced(context)
            ? child
            : ScaleTransition(
                scale: Tween(begin: Motion.dialogScale, end: 1.0).animate(fade),
                child: child,
              ),
      );
    },
  ),
);

class _StudliDialogRoute<T> extends RawDialogRoute<T> {
  _StudliDialogRoute({
    required super.pageBuilder,
    required super.transitionBuilder,
    required super.barrierLabel,
    required super.transitionDuration,
    super.barrierColor,
    super.barrierDismissible,
  });
  @override
  Duration get reverseTransitionDuration => Motion.exit;
}

Widget sheetHeader(BuildContext context, String title) => Padding(
  padding: const EdgeInsets.fromLTRB(24, 0, 12, 12),
  child: Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      SketchButton(
        Sketch.close,
        label: 'Close',
        onPressed: () => Navigator.pop(context),
      ),
    ],
  ),
);
void feedback(BuildContext context, String message, {SnackBarAction? action}) =>
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: action == null
              ? Text(message)
              : UndoMessage(key: UniqueKey(), message: message),
          action: action,
          duration: Motion.undo,
          persist: false,
          dismissDirection: DismissDirection.horizontal,
        ),
      );
String readableError(Object error) => error is PlatformException
    ? error.message ?? 'This action could not finish.'
    : error is FormatException
    ? error.message
    : 'This operation could not finish. Your saved library is retained. Try again.';

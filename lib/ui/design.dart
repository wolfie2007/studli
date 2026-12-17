import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../core/library_store.dart';
import '../core/app_failure.dart';
import 'app_icon.dart';
import 'motion.dart';
export 'motion.dart';
export 'app_icon.dart';
export 'nav_bar.dart';

const paper = Color(0xfffffefc),
    ink = Color(0xff191817),
    accent = Color(0xffeb603c),
    tint = highlightTint;
const warmCharcoal = Color(0xff201f1d);

/// The semantic error / destructive tone.
///
/// Studli's palette is warm paper, so a stock Material red would look pasted
/// on. Light mode uses a desaturated brick (5.3:1 on paper) and dark mode
/// lifts it to a warm ember (7.0:1 on charcoal). One tone, two readings, and
/// the same tone marks destructive actions and validation errors (U1/C4).
const brick = Color(0xffc0392b);
const ember = Color(0xffff8a68);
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
  // The muted tone is the app's quiet voice. In light mode it has to clear
  // 4.5:1 on the raised containers too, not only on paper, or a hint on a
  // field reads as a whisper (AX3): #6f6c65 is 4.84:1 on the raised
  // container and 5.20:1 on paper.
  final muted = dark ? const Color(0xffb6b0a5) : const Color(0xff6f6c65);
  final line = dark ? const Color(0xff45423d) : const Color(0xffe9e7e1);
  final danger = dark ? ember : brick;
  // A modal layer has to read as a layer. On the dark page the sheet would
  // otherwise be the same charcoal as the surface behind it, and the scrim
  // would be too weak to say "this layer can be dismissed" (M5).
  final layer = dark ? const Color(0xff2c2a27) : bg;
  final scrim = dark ? const Color(0x99000000) : null;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: fg,
    onPrimary: bg,
    secondary: accent,
    onSecondary: ink,
    error: danger,
    onError: dark ? warmCharcoal : paper,
    errorContainer: dark ? const Color(0xff3b241d) : const Color(0xfffbe4dc),
    onErrorContainer: dark ? ember : const Color(0xff8d2b20),
    surface: bg,
    onSurface: fg,
    onSurfaceVariant: muted,
    outline: line,
    surfaceContainerHighest: dark
        ? const Color(0xff302e2a)
        : const Color(0xfff7f6f2),
    // A raised surface needs to read as raised in both themes, so the
    // snack bar and other inverse surfaces follow the theme rather than
    // staying on the light-mode ink (C5).
    inverseSurface: dark ? const Color(0xfff4f1eb) : ink,
    onInverseSurface: dark ? warmCharcoal : paper,
    inversePrimary: accent,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Satoshi',
    scaffoldBackgroundColor: bg,
    // The moving sparkle of M3's InkSparkle reads as a separate event from
    // the press. A quiet ripple keeps the control's own spring in charge.
    splashFactory: InkRipple.splashFactory,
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
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(color: muted, width: 1.8),
    ),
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
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: fg,
      selectionColor: accent.withValues(alpha: dark ? .32 : .22),
      selectionHandleColor: accent,
    ),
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
      errorStyle: TextStyle(color: danger, fontWeight: FontWeight.w600),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: danger),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            backgroundColor: fg,
            foregroundColor: bg,
            minimumSize: const Size(48, 54),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            elevation: 0,
            animationDuration: Motion.fast,
            textStyle: const TextStyle(
              fontFamily: 'Satoshi',
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ).copyWith(
            // A keyboard user needs to see where they are. The ring uses the
            // button's own ink so it survives both themes.
            side: WidgetStateBorderSide.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: bg, width: 2)
                  : BorderSide.none,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            foregroundColor: fg,
            minimumSize: const Size(48, 52),
            side: BorderSide(color: line),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            elevation: 0,
            animationDuration: Motion.fast,
          ).copyWith(
            side: WidgetStateBorderSide.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: fg, width: 2)
                  : BorderSide(color: line),
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style:
          TextButton.styleFrom(
            foregroundColor: fg,
            minimumSize: const Size(48, 48),
            animationDuration: Motion.fast,
            textStyle: const TextStyle(
              fontFamily: 'Satoshi',
              fontWeight: FontWeight.w500,
            ),
          ).copyWith(
            side: WidgetStateBorderSide.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: fg.withValues(alpha: .55), width: 2)
                  : BorderSide.none,
            ),
          ),
    ),
    // One chip language: a quiet paper capsule at rest, an ink capsule when
    // chosen. The orange selected fill competed with the accent's meaning
    // (the primary action) and left the label at risk in dark mode.
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      selectedColor: fg,
      disabledColor: scheme.surfaceContainerHighest.withValues(alpha: .5),
      labelStyle: TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? bg : muted,
        ),
      ),
      secondaryLabelStyle: TextStyle(color: bg),
      checkmarkColor: bg,
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BorderSide.none
            : BorderSide(color: line),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 0,
      pressElevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(
        fontFamily: 'Satoshi',
        color: scheme.onInverseSurface,
        fontSize: 13,
      ),
      actionTextColor: accent,
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: layer,
      modalBarrierColor: scrim,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: layer,
      barrierColor: scrim,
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

class StudliPageTransitions extends PageTransitionsBuilder {
  const StudliPageTransitions();

  @override
  Duration get transitionDuration => Motion.slow;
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
    return _StudliBackTransition(
      route: route,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

class _StudliBackTransition extends StatefulWidget {
  const _StudliBackTransition({
    required this.route,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });
  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<_StudliBackTransition> createState() => _StudliBackTransitionState();
}

class _StudliBackTransitionState extends State<_StudliBackTransition>
    with WidgetsBindingObserver {
  late CurvedAnimation _front, _cover;
  late Listenable _frames;

  void _bind() {
    // CurvedAnimation keeps its curve when a push reverses mid-flight.
    CurvedAnimation travel(Animation<double> parent) => CurvedAnimation(
      parent: parent,
      curve: Motion.pageIn,
      reverseCurve: Motion.pageOut,
    );
    _front = travel(widget.animation);
    _cover = travel(widget.secondaryAnimation);
    _frames = Listenable.merge([_front, _cover]);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bind();
  }

  @override
  void didUpdateWidget(_StudliBackTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _front.dispose();
      _cover.dispose();
      _bind();
    }
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent event) {
    if (event.isButtonEvent ||
        !widget.route.isCurrent ||
        !widget.route.popGestureEnabled) {
      return false;
    }
    widget.route.handleStartBackGesture(progress: 1 - event.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent event) => widget
      .route
      .handleUpdateBackGestureProgress(progress: 1 - event.progress);

  @override
  void handleCancelBackGesture() => widget.route.handleCancelBackGesture();

  @override
  void handleCommitBackGesture() => widget.route.handleCommitBackGesture();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _front.dispose();
    _cover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sign = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final lite = MotionScope.liteOf(context);
    return AnimatedBuilder(
      animation: _frames,
      child: RepaintBoundary(child: widget.child),
      builder: (context, child) {
        // Both routes use the same gesture progress, including cancellation.
        final tracking = widget.route.popGestureInProgress;
        final front = tracking ? widget.animation.value : _front.value;
        final cover = tracking ? widget.secondaryAnimation.value : _cover.value;
        return FractionalTranslation(
          translation: Offset(sign * (1 - front - (lite ? 0 : .14 * cover)), 0),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              child!,
              if (!lite && cover > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: .10 * cover),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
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
  calendar,
  clock,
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
  widgets,
  private,
  motion,
  effects,
  haptics,
  person,
  classroom,
  offline,
  eyeOff,
  external,
  previous,
  undo,
  bullets,
  numbers,
  down,
  copy,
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
    Sketch.calendar => AppIcons.calendar,
    Sketch.clock => AppIcons.clock,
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
    Sketch.share => AppIcons.share,
    Sketch.edit => AppIcons.edit,
    Sketch.trash => AppIcons.delete,
    Sketch.reorder => AppIcons.sort,
    Sketch.backup => AppIcons.backup,
    Sketch.restore => AppIcons.restore,
    Sketch.arrow => AppIcons.chevronRight,
    Sketch.info => AppIcons.about,
    Sketch.reminder => AppIcons.reminder,
    Sketch.marker => AppIcons.marker,
    Sketch.text => AppIcons.text,
    Sketch.checklist => AppIcons.checklist,
    Sketch.attach => AppIcons.attach,
    Sketch.theme => AppIcons.theme,
    Sketch.widgets => AppIcons.widgets,
    Sketch.private => AppIcons.private,
    Sketch.move => AppIcons.move,
    Sketch.refresh => AppIcons.refresh,
    Sketch.motion => AppIcons.motion,
    Sketch.effects => AppIcons.effects,
    Sketch.haptics => AppIcons.haptics,
    Sketch.person => AppIcons.person,
    Sketch.classroom => AppIcons.classroom,
    Sketch.offline => AppIcons.offline,
    Sketch.eyeOff => AppIcons.eyeOff,
    Sketch.external => AppIcons.open,
    Sketch.previous => AppIcons.chevronLeft,
    Sketch.undo => AppIcons.undo,
    Sketch.bullets => AppIcons.bullets,
    Sketch.numbers => AppIcons.numbers,
    Sketch.down => AppIcons.chevronDown,
    Sketch.copy => AppIcons.copy,
    Sketch.check => null,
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
        mirrorInRtl:
            icon == Sketch.back ||
            icon == Sketch.arrow ||
            icon == Sketch.previous,
      );
    }
    // The animated check is handled above; every other symbol has a shared asset.
    throw StateError('Unmapped Studli icon: $icon');
  }
}

class SketchButton extends StatefulWidget {
  final Sketch icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final bool filled;
  final double size;
  const SketchButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onPressed,
    this.color,
    this.filled = false,
    this.size = 24,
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
          size: widget.size,
          color: widget.color,
          filled: widget.filled,
        ),
      );
    }
    return AppIconButton(
      icon: mapped,
      size: widget.size,
      semanticLabel: widget.label,
      onPressed: widget.onPressed,
      color: widget.color,
      selected: widget.filled,
      mirrorInRtl:
          widget.icon == Sketch.back ||
          widget.icon == Sketch.arrow ||
          widget.icon == Sketch.previous,
    );
  }
}

/// A static hand-drawn illustration. No entrance, boil or ink-trace motion.
/// Three illustrations keep a small touch discovery: a tapped mark.
class StoryArt extends StatefulWidget {
  final String asset;
  final double? height;

  /// Keeps the drawing's own palette instead of remapping ink, paper and
  /// neutrals onto the theme. Book covers carry their own ink/paper/orange
  /// identity: remapping them in dark mode turned an ink cover into a dark
  /// slab and left its title unreadable (V1).
  final bool fixedColors;

  const StoryArt(
    this.asset, {
    super.key,
    this.height,
    this.fixedColors = false,
  });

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
  }

  @override
  void dispose() {
    reaction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final art = ExcludeSemantics(
      child: SvgPicture.asset(
        'assets/studli/${widget.asset}.svg',
        height: widget.height,
        fit: BoxFit.contain,
        colorMapper: widget.fixedColors
            ? null
            : _StudliArtColorMapper(
                inkColor: scheme.onSurface,
                surfaceColor: scheme.surface,
                neutralColor: scheme.outline,
              ),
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
    0xff111111 || 0xff191817 => inkColor,
    0xfffffdf9 || 0xffffffff || 0xfffffefa => surfaceColor,
    0xffe9e7e1 || 0xfff8d8cb || 0xffe2e8f0 => neutralColor,
    0xffe5472b || 0xffeb603c => const Color(0xffe5472b),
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
  Widget build(BuildContext context) =>
      const ThemedStudliArt('screen-18-1', height: 180);
}

/// Only single-line titles travel. Wrapping text keeps its normal layout on
/// both routes so that words never reflow halfway through a transition.
class SubjectTitle extends StatelessWidget {
  const SubjectTitle({super.key, required this.id, required this.child});
  final String? id;
  final Text child;

  @override
  Widget build(BuildContext context) {
    if (id == null ||
        Motion.reduced(context) ||
        MotionScope.liteOf(context) ||
        MediaQuery.textScalerOf(context).scale(18) > 24) {
      return child;
    }
    final style = DefaultTextStyle.of(context).style.merge(child.style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final measure = TextPainter(
          text: TextSpan(text: child.data, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout(maxWidth: constraints.maxWidth);
        final wraps = measure.didExceedMaxLines;
        measure.dispose();
        if (wraps) return child;
        return Hero(
          tag: 'shelf-title:$id',
          transitionOnUserGestures: true,
          flightShuttleBuilder: _flight,
          child: DefaultTextStyle(style: style, child: child),
        );
      },
    );
  }

  static Widget _flight(
    BuildContext context,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext from,
    BuildContext to,
  ) {
    DefaultTextStyle endpoint(BuildContext context) =>
        (context.widget as Hero).child as DefaultTextStyle;
    final push = direction == HeroFlightDirection.push;
    final book = endpoint(push ? from : to);
    final heading = endpoint(push ? to : from);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => FittedBox(
        key: const ValueKey('subject-title-flight'),
        alignment: AlignmentDirectional.centerStart,
        fit: BoxFit.scaleDown,
        child: Text(
          (heading.child as Text).data!,
          maxLines: 1,
          style: TextStyle.lerp(book.style, heading.style, animation.value),
        ),
      ),
    );
  }
}

/// The big title at the top of a page.
///
/// One page has one name. The app bar carries the name of the page in small
/// type ("Schedule", "Storage"); this heading carries the app's voice
/// ("Your week.", "Space on this phone.") and never repeats that name. A
/// page without an app bar - the Library, Settings, Favorites - uses this
/// heading as its name (C3).
class PageHeading extends StatelessWidget {
  final String title;
  final String? subtitle, subjectId;
  final Widget? leading, trailing;

  /// Whether the title is announced as a heading.
  ///
  /// A screen reader should treat a page title as structure, not as another
  /// anonymous block of text, and it should never read as a button (AX2).
  /// Pages whose app bar already carries the title as its heading turn this
  /// off so the name is not announced twice.
  final bool isHeading;

  const PageHeading(
    this.title, {
    super.key,
    this.subtitle,
    this.subjectId,
    this.leading,
    this.trailing,
    this.isHeading = true,
  });
  Widget _title(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Semantics(
      header: isHeading,
      child: SubjectTitle(
        id: subjectId,
        child: Text(
          title,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontSize:
                constraints.maxWidth < 300 &&
                    MediaQuery.textScalerOf(context).scale(31) > 43
                ? 28
                : 31,
          ),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
    child:
        MediaQuery.textScalerOf(context).scale(31) > 43 &&
            trailing != null &&
            (title.length > 10 || leading != null)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(context),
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
                    _title(context),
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

/// Why a pane is empty.
///
/// "Nothing here yet" and "nothing matched" are different situations, and the
/// copy has to say which one it is: the first is an invitation to add
/// something, the second needs a way back to everything (U3).
enum EmptyReason {
  /// Nothing has arrived yet. The pane is waiting for its first item.
  nothingYet,

  /// A query or a filter was applied and nothing matched it.
  nothingMatched,

  /// The pane could not be read.
  failed,
}

/// The one empty state.
///
/// Every pane that has nothing to show says so the same way: the reason, the
/// words, and - when something was searched or filtered - the action that
/// puts everything back. The copy is plain and the reset is a real button, so
/// no pane is a dead end (U3).
class EmptyState extends StatelessWidget {
  /// The headline. When it is omitted the query decides the wording.
  final String? title;
  final String body;

  /// A custom action. When it is omitted, [onReset] builds the standard one.
  final Widget? action;
  final Widget? art;
  final Sketch icon;
  final EmptyReason reason;

  /// The query or filter that produced the empty result.
  final String? query;

  /// What was searched for, used in the headline ("No subject matches ...").
  final String? noun;

  /// The label of the standard reset action.
  final String? resetLabel;
  final VoidCallback? onReset;

  const EmptyState({
    super.key,
    this.title,
    required this.body,
    this.action,
    this.art,
    this.icon = Sketch.book,
    this.reason = EmptyReason.nothingYet,
    this.query,
    this.noun,
    this.resetLabel,
    this.onReset,
  });

  /// Nothing yet: the pane is waiting for its first item.
  const EmptyState.notYet({
    super.key,
    required String this.title,
    required this.body,
    this.action,
    this.art,
    this.icon = Sketch.book,
  }) : reason = EmptyReason.nothingYet,
       query = null,
       noun = null,
       resetLabel = null,
       onReset = null;

  /// Nothing matched: the headline names the query and the action puts it
  /// back.
  const EmptyState.noMatch({
    super.key,
    required this.query,
    required this.body,
    this.title,
    this.action,
    this.art,
    this.icon = Sketch.search,
    this.noun,
    this.resetLabel = 'Clear search',
    this.onReset,
  }) : reason = EmptyReason.nothingMatched;

  /// The pane could not be read.
  const EmptyState.failed({
    super.key,
    required String this.title,
    required this.body,
    this.action,
    this.art,
    this.icon = Sketch.info,
  }) : reason = EmptyReason.failed,
       query = null,
       noun = null,
       resetLabel = null,
       onReset = null;

  String get _title {
    final given = title;
    if (given != null) return given;
    final q = query;
    if (q == null || q.isEmpty) return 'Nothing here yet.';
    return noun == null ? 'Nothing matches “$q”.' : 'No $noun matches “$q”.';
  }

  Widget? get _action {
    if (action != null) return action;
    if (onReset == null) return null;
    return PressScale(
      child: FilledButton(
        onPressed: onReset,
        child: Text(resetLabel ?? 'Start over'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final action = _action;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (art != null)
            Center(child: art!)
          else if (icon == Sketch.book)
            const Center(child: ThemedStudliArt('screen-18-1', height: 180))
          else if (icon == Sketch.heart)
            const Center(child: ThemedStudliArt('screen-20-1', height: 180))
          else if (icon == Sketch.search)
            const Center(child: ThemedStudliArt('screen-04-0', height: 180))
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: SketchIcon(icon, size: 28),
            ),
          const SizedBox(height: 24),
          Text(
            _title,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: reason == EmptyReason.failed ? scheme.error : null,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            body,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (action != null) ...[
            const SizedBox(height: 24),
            SizedBox(width: double.infinity, child: action),
          ],
        ],
      ),
    );
  }
}

/// The bottom padding a scrolling surface needs so its last row clears the
/// floating chrome and the system keyboard.
///
/// The chrome hides while the keyboard is up, but its room is always reserved
/// so returning lists do not jump; the reported keyboard inset is added too
/// (V6).
double listBottomPadding(BuildContext context, {double chrome = 112}) {
  final keyboard = MediaQuery.viewInsetsOf(context).bottom;
  final safe = MediaQuery.paddingOf(context).bottom;
  return chrome + safe + (keyboard > 0 ? keyboard : 0);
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

/// The tab bar itself lives in `nav_bar.dart` — `StudliNav`, `StudliFrost`
/// and friends are exported from this library for the whole app.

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
      // The controller already supplies the spring. A second easing curve
      // would put the sheet ahead of the finger when a drag interrupts it.
      curve: Curves.linear,
      reverseCurve: Curves.linear,
      duration: Motion.time(context, Motion.base),
      reverseDuration: Motion.time(context, Motion.exit),
    ),
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (context) => IgnorePointer(
      ignoring: ModalRoute.isCurrentOf(context) == false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(child: child),
          ),
        ),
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
    barrierColor: Theme.of(context).dialogTheme.barrierColor ?? Colors.black54,
    transitionDuration: Motion.time(context, Motion.base),
    pageBuilder: (context, a, b) => IgnorePointer(
      ignoring: ModalRoute.isCurrentOf(context) == false,
      child: SafeArea(child: Builder(builder: builder)),
    ),
    transitionBuilder: (context, animation, secondary, child) {
      if (Motion.reduced(context)) return child;
      final travel = animation.drive(
        CurveTween(curve: const Cubic(.22, .55, .34, 1)),
      );
      return FadeTransition(
        opacity: animation.drive(CurveTween(curve: Curves.easeInOut)),
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .035),
            end: Offset.zero,
          ).animate(travel),
          child: ScaleTransition(
            scale: Tween(begin: Motion.dialogScale, end: 1.0).animate(travel),
            child: child,
          ),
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
  Duration get reverseTransitionDuration =>
      transitionDuration == Duration.zero ? Duration.zero : Motion.exit;
}

Widget sheetHeader(BuildContext context, String title) => Builder(
  builder: (sheetContext) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(sheetContext).textTheme.titleLarge,
          ),
        ),
        SketchButton(
          Sketch.close,
          label: 'Close',
          onPressed: () {
            if (ModalRoute.isCurrentOf(sheetContext) == true) {
              Navigator.pop(sheetContext);
            }
          },
        ),
      ],
    ),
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
String readableError(Object error) {
  if (error is GoogleSignInException) {
    return switch (error.code) {
      GoogleSignInExceptionCode.canceled => 'Google sign-in was canceled.',
      GoogleSignInExceptionCode.interrupted =>
        'Google sign-in was interrupted. Try again.',
      GoogleSignInExceptionCode.uiUnavailable =>
        'Google sign-in could not open here. If this is a school account, connect from the profile where the account is signed in.',
      GoogleSignInExceptionCode.userMismatch =>
        'A different Google account was chosen. Try connecting again.',
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Google sign-in is not set up correctly right now.',
      _ => 'Google sign-in could not finish. Try again.',
    };
  }
  return AppFailure.from(error).message;
}

/// One visual style for every failure: the brick tone, a line of copy, and
/// optionally the way out. Failures are named, not guessed (C4).
class FailureNotice extends StatelessWidget {
  final AppFailure failure;
  final Widget? action;
  const FailureNotice({super.key, required this.failure, this.action});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.error.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SketchIcon(Sketch.info, size: 20, color: scheme.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  failure.message,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          if (failure.detail != null) ...[
            const SizedBox(height: 8),
            Text(
              failure.detail!,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onErrorContainer),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerLeft, child: action),
          ],
        ],
      ),
    );
  }
}

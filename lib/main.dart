import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'core/library_store.dart';
import 'core/indexer.dart';
import 'core/platform_bridge.dart';
import 'ui/design.dart';
import 'ui/cold_launch.dart';
import 'ui/opening.dart';

bool _fontLicensesRegistered = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!_fontLicensesRegistered) {
    _fontLicensesRegistered = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        'Satoshi',
        'Cabinet Grotesk',
      ], await rootBundle.loadString('assets/fonts/NOTICE.txt'));
    });
  }
  // Warm the shared brand vector in the background. Awaiting it here delayed
  // runApp and the first frame; the cold launch paints the wordmark instantly
  // and swaps in the mark as soon as this resolves.
  unawaited(StudliMark.load().catchError((_) => <String, dynamic>{}));
  runApp(const StudyLibraryBootstrap());
}

/// Instant launch host: paints frame 0 in the system palette immediately
/// while asynchronous store initialization runs concurrently.
class StudyLibraryBootstrap extends StatefulWidget {
  const StudyLibraryBootstrap({
    super.key,
    this.openStore,
    this.slowOpeningDelay = const Duration(seconds: 12),
  });

  final Future<LibraryStore> Function()? openStore;
  final Duration slowOpeningDelay;

  @override
  State<StudyLibraryBootstrap> createState() => _StudyLibraryBootstrapState();
}

class _StudyLibraryBootstrapState extends State<StudyLibraryBootstrap> {
  LibraryStore? store;
  LibraryIndexer? indexer;
  Object? error;
  Timer? _openingTimer;
  bool _slowOpening = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    if (_opening) return;
    _opening = true;
    _openingTimer?.cancel();
    _openingTimer = Timer(widget.slowOpeningDelay, () {
      if (mounted && store == null && error == null) {
        setState(() => _slowOpening = true);
      }
    });
    try {
      final s = await (widget.openStore?.call() ?? LibraryStore.open());
      final idx = LibraryIndexer(s, startupDeferred: true);
      if (!mounted) {
        await idx.shutdown();
        await s.close();
        return;
      }
      _openingTimer?.cancel();
      setState(() {
        store = s;
        indexer = idx;
        error = null;
        _slowOpening = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || store != s) return;
        unawaited(
          s.runStartupMaintenance().catchError((Object error) {
            debugPrint('Startup maintenance deferred: $error');
          }),
        );
      });
    } catch (e) {
      _openingTimer?.cancel();
      if (mounted) setState(() => error = e);
    } finally {
      _opening = false;
    }
  }

  @override
  void dispose() {
    _openingTimer?.cancel();
    final ownedIndexer = indexer;
    final ownedStore = store;
    unawaited(() async {
      await ownedIndexer?.shutdown();
      await ownedStore?.close();
    }());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (error != null || _slowOpening) {
      final lightTheme = libraryTheme(Brightness.light);
      final darkTheme = libraryTheme(Brightness.dark);
      return MaterialApp(
        title: 'Studli',
        debugShowCheckedModeBanner: false,
        theme: lightTheme,
        darkTheme: darkTheme,
        builder: (context, child) => Theme(
          data: Theme.of(context).copyWith(
            splashFactory: MediaQuery.disableAnimationsOf(context)
                ? NoSplash.splashFactory
                : InkRipple.splashFactory,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SafeArea(
            child: EmptyState(
              title: error == null
                  ? 'Opening library'
                  : 'Your library needs attention.',
              body: error == null
                  ? 'Opening is taking too long. Close Studli and try again.'
                  : error is TimeoutException
                  ? 'Library is busy. Try opening again.'
                  : readableError(error!),
              action: error == null
                  ? null
                  : PressScale(
                      child: FilledButton(
                        onPressed: () {
                          setState(() {
                            error = null;
                            _slowOpening = false;
                          });
                          _boot();
                        },
                        child: const Text('Try opening again'),
                      ),
                    ),
            ),
          ),
        ),
      );
    }
    return StudyLibraryApp(store: store, indexer: indexer);
  }
}

class StudyLibraryApp extends StatefulWidget {
  final LibraryStore? store;
  final LibraryIndexer? indexer;
  const StudyLibraryApp({super.key, this.store, this.indexer});
  @override
  State<StudyLibraryApp> createState() => _StudyLibraryAppState();
}

class _StudyLibraryAppState extends State<StudyLibraryApp> {
  LibraryStore? get store => widget.store;
  LibraryIndexer? get indexer => widget.indexer;
  late String theme;
  late String motion;
  late bool haptics;
  late bool lite;
  late final lightTheme = libraryTheme(Brightness.light);
  late final darkTheme = libraryTheme(Brightness.dark);

  /// The appearance the launch window already shows, so the native side is
  /// only told when it actually changes (V9).
  Brightness? launchBrightness;

  void syncLaunchTheme(Brightness brightness) {
    if (launchBrightness == brightness) return;
    launchBrightness = brightness;
    unawaited(
      PlatformBridge.setLaunchTheme(
        dark: brightness == Brightness.dark,
      ).catchError((_) {}),
    );
  }

  @override
  void initState() {
    super.initState();
    final s = widget.store;
    if (s != null) {
      theme = s.theme;
      motion = s.motion;
      haptics = s.settings['haptics'] != false;
      lite = s.settings['motionTier'] == 'lite';
      s.addListener(settingsChanged);
    } else {
      theme = 'system';
      motion = 'system';
      haptics = true;
      lite = false;
    }
  }

  void settingsChanged() {
    final s = store;
    if (s == null || !mounted) return;
    final nextHaptics = s.settings['haptics'] != false;
    final nextLite = s.settings['motionTier'] == 'lite';
    if (theme != s.theme ||
        motion != s.motion ||
        haptics != nextHaptics ||
        lite != nextLite) {
      setState(() {
        theme = s.theme;
        motion = s.motion;
        haptics = nextHaptics;
        lite = nextLite;
      });
    }
  }

  @override
  void didUpdateWidget(StudyLibraryApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != store) {
      oldWidget.store?.removeListener(settingsChanged);
      store?.addListener(settingsChanged);
      final s = store;
      if (s != null) {
        theme = s.theme;
        motion = s.motion;
        haptics = s.settings['haptics'] != false;
        lite = s.settings['motionTier'] == 'lite';
      }
    }
  }

  @override
  void dispose() {
    store?.removeListener(settingsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Studli',
    restorationScopeId: 'studli',
    themeAnimationDuration:
        motion == 'reduced' ||
            WidgetsBinding
                .instance
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations
        ? Duration.zero
        : Motion.slow,
    debugShowCheckedModeBanner: false,
    builder: (context, child) {
      // The launch window is painted before Flutter runs, so it follows the
      // appearance the app itself is in (V9).
      syncLaunchTheme(switch (theme) {
        'light' => Brightness.light,
        'dark' => Brightness.dark,
        _ => MediaQuery.platformBrightnessOf(context),
      });
      final calm =
          MediaQuery.disableAnimationsOf(context) || motion == 'reduced';
      return MotionScope(
        lite: lite,
        haptics: haptics,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: calm),
          child: Theme(
            // A splash is an animation too. Reduced motion keeps the press
            // highlight and the springless color shift, but drops the ripple.
            data: Theme.of(context).copyWith(
              splashFactory: calm
                  ? NoSplash.splashFactory
                  : InkRipple.splashFactory,
            ),
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness:
                    Theme.of(context).brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
                systemNavigationBarColor: Theme.of(context).colorScheme.surface,
                systemNavigationBarIconBrightness:
                    Theme.of(context).brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
                systemNavigationBarContrastEnforced: false,
              ),
              child: child!,
            ),
          ),
        ),
      );
    },
    theme: lightTheme,
    darkTheme: darkTheme,
    themeMode: switch (theme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    home: ColdLaunch(store: store, indexer: indexer),
  );
}

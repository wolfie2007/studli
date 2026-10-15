import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'core/library_store.dart';
import 'core/indexer.dart';
import 'ui/design.dart';
import 'ui/library_shell.dart';
bool _fontLicensesRegistered = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize();
  if (!_fontLicensesRegistered) {
    _fontLicensesRegistered = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        'Satoshi',
        'Cabinet Grotesk',
      ], await rootBundle.loadString('assets/fonts/NOTICE.txt'));
    });
  }
  runApp(
    LiquidGlassWidgets.wrap(
      adaptiveQuality: true,
      respectSystemAccessibility: true,
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: GlassThemeData(
        light: const GlassThemeVariant(
          settings: GlassThemeSettings(
            thickness: 22,
            blur: 4,
            refractiveIndex: 1.12,
            chromaticAberration: 0.15,
            glassColor: Color(0x26FFFFFF),
          ),
          quality: GlassQuality.premium,
        ),
        dark: const GlassThemeVariant(
          settings: GlassThemeSettings(
            thickness: 26,
            blur: 6,
            refractiveIndex: 1.12,
            chromaticAberration: 0.15,
            glassColor: Color(0x331C1B1A),
          ),
          quality: GlassQuality.premium,
        ),
      ),
      child: const StudyLibraryBootstrap(),
    ),
  );
}

/// Instant launch host: paints frame 0 in the system palette immediately
/// while asynchronous store initialization runs concurrently.
class StudyLibraryBootstrap extends StatefulWidget {
  const StudyLibraryBootstrap({super.key});

  @override
  State<StudyLibraryBootstrap> createState() => _StudyLibraryBootstrapState();
}

class _StudyLibraryBootstrapState extends State<StudyLibraryBootstrap> {
  LibraryStore? store;
  LibraryIndexer? indexer;
  Object? error;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final s = await LibraryStore.open();
      final idx = LibraryIndexer(s, startupDeferred: true);
      if (!mounted) return;
      setState(() {
        store = s;
        indexer = idx;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lightTheme = libraryTheme(Brightness.light);
    final darkTheme = libraryTheme(Brightness.dark);

    if (error != null) {
      return MaterialApp(
        title: 'Studli',
        debugShowCheckedModeBanner: false,
        theme: lightTheme,
        darkTheme: darkTheme,
        home: Scaffold(
          body: SafeArea(
            child: EmptyState(
              title: 'Your library needs attention.',
              body: readableError(error!),
              action: FilledButton(
                onPressed: () {
                  setState(() => error = null);
                  _boot();
                },
                child: const Text('Try opening again'),
              ),
            ),
          ),
        ),
      );
    }

    if (store == null || indexer == null) {
      // Immediate frame 0 paper canvas. Matches native splash seamlessly.
      return MaterialApp(
        title: 'Studli',
        debugShowCheckedModeBanner: false,
        theme: lightTheme,
        darkTheme: darkTheme,
        home: AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.dark,
            systemNavigationBarContrastEnforced: false,
          ),
          child: Scaffold(
            backgroundColor: lightTheme.scaffoldBackgroundColor,
            body: const SizedBox.expand(),
          ),
        ),
      );
    }

    return StudyLibraryApp(store: store!, indexer: indexer!);
  }
}

class StudyLibraryApp extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  const StudyLibraryApp({
    super.key,
    required this.store,
    required this.indexer,
  });
  @override
  State<StudyLibraryApp> createState() => _StudyLibraryAppState();
}

class _StudyLibraryAppState extends State<StudyLibraryApp> {
  LibraryStore get store => widget.store;
  LibraryIndexer get indexer => widget.indexer;
  late String theme;
  late String motion;
  late bool haptics;
  late bool lite;
  late final lightTheme = libraryTheme(Brightness.light);
  late final darkTheme = libraryTheme(Brightness.dark);

  @override
  void initState() {
    super.initState();
    theme = store.theme;
    motion = store.motion;
    haptics = store.settings['haptics'] != false;
    lite = store.settings['motionTier'] == 'lite';
    store.addListener(settingsChanged);
  }

  void settingsChanged() {
    final nextHaptics = store.settings['haptics'] != false;
    final nextLite = store.settings['motionTier'] == 'lite';
    if (mounted &&
        (theme != store.theme ||
            motion != store.motion ||
            haptics != nextHaptics ||
            lite != nextLite)) {
      setState(() {
        theme = store.theme;
        motion = store.motion;
        haptics = nextHaptics;
        lite = nextLite;
      });
    }
  }

  @override
  void didUpdateWidget(StudyLibraryApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != store) {
      oldWidget.store.removeListener(settingsChanged);
      store.addListener(settingsChanged);
      theme = store.theme;
      motion = store.motion;
      haptics = store.settings['haptics'] != false;
      lite = store.settings['motionTier'] == 'lite';
    }
  }

  @override
  void dispose() {
    store.removeListener(settingsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Studli',
    restorationScopeId: 'studli',
    themeAnimationDuration:
        store.motion == 'reduced' ||
            WidgetsBinding
                .instance
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations
        ? Duration.zero
        : Motion.slow,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => MotionScope(
      lite: lite,
      haptics: haptics,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations:
              MediaQuery.disableAnimationsOf(context) ||
              store.motion == 'reduced',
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
    theme: lightTheme,
    darkTheme: darkTheme,
    themeMode: switch (store.theme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    home: LibraryShell(store: store, indexer: indexer),
  );
}

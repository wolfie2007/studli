import 'package:flutter/material.dart' hide DataRow;
import 'dart:math' as math;
import '../core/library_store.dart';
import '../core/indexer.dart';
import '../core/models.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'backup_pages.dart';
import 'import_page.dart';
import 'reader_page.dart';
import 'search_page.dart';
import 'note_editor.dart';
import 'subject_forms.dart';
import '../features/classroom_sync/classroom_sync_page.dart';

class SettingsPage extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer? indexer;
  final ScrollController? scrollController;
  final bool active;
  const SettingsPage({
    super.key,
    required this.store,
    this.indexer,
    this.scrollController,
    this.active = true,
  });
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  LibraryStore get store => widget.store;
  LibraryIndexer? get indexer => widget.indexer;
  ScrollController? get scrollController => widget.scrollController;
  Future<List<DataRow>> totalsFuture = Future.value([]);
  Future<int> storageFuture = Future.value(0);
  bool dirty = true;
  DateTime? lastScan;
  @override
  void initState() {
    super.initState();
    store.addListener(changed);
  }

  void changed() {
    dirty = true;
    if (mounted && widget.active) setState(() {});
  }

  @override
  void didUpdateWidget(SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      dirty = true;
      lastScan = null;
    }
  }

  @override
  void dispose() {
    store.removeListener(changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (dirty && widget.active) {
      dirty = false;
      totalsFuture = store.db.rawQuery(
        'SELECT type,COUNT(*) AS count,COALESCE(SUM(size),0) AS bytes FROM materials WHERE deletedUntil IS NULL GROUP BY type',
      );
      final now = DateTime.now();
      if (lastScan == null ||
          now.difference(lastScan!) > const Duration(seconds: 5)) {
        lastScan = now;
        storageFuture = store.storageBytes();
      }
    }
    return ListView(
      controller: scrollController,
      key: const PageStorageKey('settings'),
      padding: EdgeInsets.only(
        bottom: 112 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        const PageHeading('Settings'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: PressScale(
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => StoragePage(store: store)),
              ),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: FutureBuilder<List<DataRow>>(
                  future: totalsFuture,
                  builder: (context, snapshot) {
                    final rows = snapshot.data ?? [];
                    final total = rows.fold<int>(
                      0,
                      (n, r) => n + (r['bytes'] as int),
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(child: Text('On this phone')),
                            Text(
                              formatBytes(total),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: Motion.time(
                            context,
                            const Duration(milliseconds: 650),
                          ),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) =>
                              LinearProgressIndicator(
                                value: value.clamp(0.0, 1.0),
                                minHeight: 5,
                                borderRadius: BorderRadius.circular(5),
                              ),
                        ),
                        const SizedBox(height: 12),
                        FutureBuilder<int>(
                          future: storageFuture,
                          builder: (context, s) => s.hasData
                              ? Text(
                                  '${formatBytes(s.data!)} including search data and local working copies',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                )
                              : const SizedBox.shrink(),
                        ),
                        Text(
                          rows.isEmpty
                              ? 'Your shelf has room to grow.'
                              : rows
                                    .map(
                                      (r) =>
                                          '${r['type'] == 'pdf'
                                              ? 'PDFs'
                                              : r['type'] == 'image'
                                              ? 'Images'
                                              : 'Notes'} ${formatBytes(r['bytes'] as int)}',
                                    )
                                    .join(' · '),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SectionLabel('Backup'),
        row(
          context,
          'Back up now',
          store.settings['lastBackupAt'] == null
              ? 'No backup saved yet'
              : 'Last saved ${store.settings['lastBackupAt']}',
          Sketch.backup,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => CreateBackupPage(store: store)),
          ),
        ),
        row(
          context,
          'Restore backup',
          'Merge or replace from a local file',
          Sketch.restore,
          () => chooseRestore(context, store),
        ),
        row(
          context,
          'Backup reminder',
          store.settings['reminder'] as String? ?? 'Off',
          Sketch.reminder,
          () => reminders(context),
        ),
        const SectionLabel('Google Classroom'),
        row(
          context,
          store.settings['classroomConnected'] == true
              ? 'Classroom sync'
              : 'Connect Google Classroom',
          store.settings['classroomConnected'] == true
              ? store.settings['classroomNeedsReconnect'] == true
                    ? 'Reconnect needed · Downloaded files are safe'
                    : 'Optional · One-way download'
              : 'Optional · Files stay on this phone',
          Sketch.folder,
          () => openClassroom(context),
        ),
        const SectionLabel('Search'),
        PressScale(
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            secondary: const SketchIcon(Sketch.search),
            title: const Text('Typo tolerance'),
            value: store.settings['typoTolerance'] != false,
            onChanged: (v) => store.setSetting('typoTolerance', v),
          ),
        ),
        row(
          context,
          'Rebuild search index',
          'Read your saved files again',
          Sketch.refresh,
          () => rebuild(context),
        ),
        const SectionLabel('App'),
        row(
          context,
          'Appearance',
          store.theme,
          Sketch.theme,
          () => choose(
            context,
            'Appearance',
            ['system', 'light', 'dark'],
            store.theme,
            (v) => store.setSetting('theme', v),
          ),
        ),
        row(
          context,
          'Motion',
          store.motion,
          Sketch.marker,
          () => choose(
            context,
            'Motion',
            ['system', 'reduced'],
            store.motion,
            (v) => store.setSetting('motion', v),
          ),
        ),
        row(
          context,
          'Your name',
          (store.profile['name'] as String? ?? '').isEmpty
              ? 'Optional · On this phone'
              : store.profile['name'] as String,
          Sketch.text,
          () => profile(context),
        ),
        row(
          context,
          'About Studli',
          '1.0.0',
          Sketch.info,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AboutPage(store: store)),
          ),
        ),
        row(
          context,
          'Offline library',
          'Still right here',
          Sketch.private,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OfflinePage(store: store, indexer: indexer),
            ),
          ),
        ),
      ],
    );
  }

  Widget row(
    BuildContext context,
    String title,
    String value,
    Sketch icon,
    VoidCallback tap,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Column(
      children: [
        PressScale(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SketchIcon(icon, size: 24),
            title: Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(value),
            trailing: const SketchIcon(Sketch.arrow, size: 20),
            onTap: tap,
          ),
        ),
        const Divider(),
      ],
    ),
  );

  Future<void> openClassroom(BuildContext context) async {
    if (store.settings['classroomConnected'] != true) {
      final connected = await showClassroomConnectSheet(context, store);
      if (!connected || !context.mounted) return;
    }
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ClassroomSyncPage(store: store)),
    );
  }

  Future<void> choose(
    BuildContext context,
    String label,
    List<String> choices,
    String selected,
    Future<void> Function(String) save,
  ) async {
    final value = await sheet<(String, Offset)>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, label),
          for (final choice in choices)
            Builder(
              builder: (rowContext) => PressScale(
                child: ListTile(
                  title: Text(
                    '${choice[0].toUpperCase()}${choice.substring(1)}',
                  ),
                  trailing: choice == selected
                      ? const SketchIcon(Sketch.check)
                      : null,
                  onTap: () {
                    final box = rowContext.findRenderObject() as RenderBox;
                    Navigator.pop(rowContext, (
                      choice,
                      box.localToGlobal(box.size.center(Offset.zero)),
                    ));
                  },
                ),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (value == null || !context.mounted) return;
    Motion.haptic(context);
    if (label == 'Appearance') {
      await _revealTheme(context, value.$1, value.$2, save);
    } else {
      await save(value.$1);
    }
  }

  Future<void> reminders(BuildContext context) async {
    bool allowed = false;
    try {
      allowed = await PlatformBridge.notificationPermission();
    } catch (_) {}
    if (!context.mounted) return;
    String rhythm = store.settings['reminder'] as String? ?? 'off';
    final value = await sheet<String>(
      context,
      StatefulBuilder(
        builder: (context, set) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              sheetHeader(context, 'Pick a gentle rhythm.'),
              const Text(
                'You choose when to make a local backup. Studli only reminds you; it never uploads your library.',
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  for (final r in ['weekly', 'monthly'])
                    PressScale(
                      child: ChoiceChip(
                        label: Text(r == 'weekly' ? 'Weekly' : 'Monthly'),
                        selected: rhythm == r,
                        onSelected: (_) => set(() => rhythm = r),
                      ),
                    ),
                ],
              ),
              if (!allowed) ...[
                const SizedBox(height: 20),
                const Text(
                  'Notifications are off. Your choice is kept until you allow them.',
                ),
                PressScale(
                  child: TextButton(
                    onPressed: () async {
                      final permission =
                          await PlatformBridge.notificationPermission(
                            request: true,
                          );
                      set(() => allowed = permission);
                      if (!permission) {
                        await PlatformBridge.notificationSettings();
                      }
                    },
                    child: const Text('Enable in Android'),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, rhythm),
                  child: const Text('Save reminder'),
                ),
              ),
              PressScale(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, 'off'),
                  child: const Text('Turn reminders off'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (value != null) {
      await store.setSetting('reminder', value);
      try {
        await PlatformBridge.reminder(value);
      } catch (_) {}
    }
  }

  Future<void> rebuild(BuildContext context) async {
    final ok = await studliDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rebuild the search index?'),
        content: const Text(
          'Your files stay safe. Search may take a few minutes while Studli reads them again.',
        ),
        actions: [
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
          ),
          PressScale(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Rebuild index'),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.lock.synchronized(() async {
      await store.db.transaction((tx) async {
        await tx.delete('pages');
        await tx.delete('tokens', where: 'page>0');
        await tx.update('materials', {
          'state': 'queued',
          'indexed': 0,
          'total': 0,
        }, where: "type!='note' AND deletedUntil IS NULL");
      });
    });
    indexer?.paused = false;
    indexer?.kick();
    store.changed();
    if (context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => IndexProgressPage(store: store, indexer: indexer),
        ),
      );
    }
  }

  Future<void> profile(BuildContext context) async {
    final input = TextEditingController(
      text: store.profile['name'] as String? ?? '',
    );
    await sheet(
      context,
      Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            sheetHeader(context, 'Your name'),
            TextField(
              controller: input,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Name (optional)'),
            ),
            const Text('This stays on your phone. No account.'),
            const SizedBox(height: 20),
            PressScale(
              child: FilledButton(
                onPressed: () async {
                  await store.saveProfile({
                    ...store.profile,
                    'name': input.text,
                  });
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
    input.dispose();
  }
}

Future<void> _revealTheme(
  BuildContext context,
  String target,
  Offset origin,
  Future<void> Function(String) save,
) async {
  if (Motion.reduced(context)) {
    await save(target);
    return;
  }
  final overlay = Overlay.of(context, rootOverlay: true);
  final navigator = Navigator.of(context, rootNavigator: true);
  final controller = AnimationController(
    vsync: navigator,
    duration: const Duration(milliseconds: 380),
  );
  final brightness = target == 'system'
      ? MediaQuery.platformBrightnessOf(context)
      : target == 'dark'
      ? Brightness.dark
      : Brightness.light;
  final entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: CustomPaint(
        painter: _ThemeRevealPainter(
          controller,
          origin,
          brightness == Brightness.dark ? warmCharcoal : paper,
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    await controller.animateTo(
      .98,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
    await save(target);
    await controller.animateTo(
      1,
      duration: const Duration(milliseconds: 20),
      curve: Curves.easeOutCubic,
    );
  } finally {
    entry.remove();
    controller.dispose();
  }
}

class _ThemeRevealPainter extends CustomPainter {
  final Animation<double> progress;
  final Offset origin;
  final Color color;
  _ThemeRevealPainter(this.progress, this.origin, this.color)
    : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final maxRadius = [
      origin.distance,
      (origin - Offset(size.width, 0)).distance,
      (origin - Offset(0, size.height)).distance,
      (origin - Offset(size.width, size.height)).distance,
    ].reduce(math.max);

    final t = Curves.easeOutCubic.transform(progress.value);
    final currentRadius = maxRadius * t;
    if (currentRadius <= 0) return;

    final feather = math.min(36.0, currentRadius * 0.25);
    final shader = RadialGradient(
      center: Alignment(
        (origin.dx / size.width) * 2 - 1,
        (origin.dy / size.height) * 2 - 1,
      ),
      radius: currentRadius / math.max(size.width, size.height),
      colors: [
        color,
        color,
        color.withValues(alpha: 0.85),
        color.withValues(alpha: 0.0),
      ],
      stops: [
        0.0,
        math.max(0.0, 1.0 - feather / currentRadius),
        math.max(0.0, 1.0 - (feather * 0.5) / currentRadius),
        1.0,
      ],
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawCircle(origin, currentRadius, Paint()..shader = shader);

    final rimWidth = math.min(2.5, currentRadius * 0.05);
    final rimColor = (color == warmCharcoal ? Colors.white : Colors.black)
        .withValues(alpha: (1.0 - t) * 0.18);
    canvas.drawCircle(
      origin,
      currentRadius,
      Paint()
        ..color = rimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = rimWidth,
    );
  }

  @override
  bool shouldRepaint(_ThemeRevealPainter oldDelegate) =>
      oldDelegate.origin != origin || oldDelegate.color != color;
}

class IndexProgressPage extends StatelessWidget {
  final LibraryStore store;
  final LibraryIndexer? indexer;
  const IndexProgressPage({super.key, required this.store, this.indexer});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Search index')),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) => FutureBuilder<List<MaterialItem>>(
        future: store.materials(limit: 100000),
        builder: (context, snapshot) {
          final files = (snapshot.data ?? [])
              .where((m) => m.type != 'note')
              .toList();
          final done = files
              .where(
                (m) => ['complete', 'partial', 'unreadable'].contains(m.state),
              )
              .length;
          final finished =
              snapshot.hasData &&
              files.every((m) => !['queued', 'indexing'].contains(m.state));
          return ListView(
            children: [
              PageHeading(
                !snapshot.hasData
                    ? 'Reading your index…'
                    : done == files.length
                    ? 'Ready to search.'
                    : finished
                    ? 'Some files need attention.'
                    : 'Refreshing your search.',
                subtitle: '$done of ${countLabel(files.length, 'file')}',
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: LinearProgressIndicator(
                  value: files.isEmpty ? 1 : done / files.length,
                ),
              ),
              for (final file in files)
                PressScale(
                  child: ListTile(
                    leading: SketchIcon(
                      file.type == 'pdf' ? Sketch.pdf : Sketch.image,
                    ),
                    title: Text(file.title),
                    subtitle: Text(file.coverage),
                    trailing: file.state == 'failed'
                        ? PressScale(
                            child: TextButton(
                              onPressed: () => indexer?.retry(file.id),
                              child: const Text('Retry'),
                            ),
                          )
                        : null,
                  ),
                ),
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('You can keep reading while the index rebuilds.'),
              ),
              PressScale(
                child: TextButton(
                  onPressed: () {
                    if (!finished) indexer?.paused = true;
                    Navigator.pop(context);
                  },
                  child: Text(
                    finished
                        ? 'Done'
                        : 'Cancel rebuild · Resume when reopening',
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class OfflinePage extends StatelessWidget {
  final LibraryStore store;
  final LibraryIndexer? indexer;
  const OfflinePage({super.key, required this.store, this.indexer});
  Future<void> openPdf(BuildContext context) async {
    final files = await store.materials(type: 'pdf', limit: 1);
    if (!context.mounted) return;
    if (files.isEmpty) {
      feedback(context, 'Import a PDF from your Library first.');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ReaderPage(store: store, indexer: indexer!, item: files.first),
      ),
    );
  }

  Future<void> note(BuildContext context) async {
    final subjects = await store.subjects();
    if (!context.mounted) return;
    final id = subjects.isEmpty
        ? await editSubject(context, store)
        : subjects.first.id;
    if (id == null || !context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditorPage(store: store, subjectId: id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Offline library')),
    body: ListView(
      children: [
        const PageHeading('Still right here.', subtitle: 'Offline and private'),
        const StoryArt('screen-68-0', height: 140),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Your saved files, notes and content search work without internet.',
          ),
        ),
        for (final action in <(String, Sketch, VoidCallback)>[
          ('Open a saved PDF', Sketch.pdf, () => openPdf(context)),
          (
            'Search indexed text',
            Sketch.search,
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SearchPage(
                  store: store,
                  indexer: indexer!,
                  childRoute: true,
                ),
              ),
            ),
          ),
          ('Edit a note', Sketch.note, () => note(context)),
          (
            'Make a local backup',
            Sketch.backup,
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CreateBackupPage(store: store)),
            ),
          ),
        ])
          PressScale(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 8,
              ),
              leading: SketchIcon(action.$2),
              title: Text(action.$1),
              subtitle: const Text('Available offline'),
              trailing: const SketchIcon(Sketch.arrow, size: 20),
              onTap: action.$3,
            ),
          ),
      ],
    ),
  );
}

class StoragePage extends StatelessWidget {
  final LibraryStore store;
  const StoragePage({super.key, required this.store});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Storage')),
    body: ListView(
      children: [
        const PageHeading('Space on this phone.'),
        FutureBuilder<int>(
          future: store.storageBytes(),
          builder: (context, s) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              s.hasData
                  ? 'Studli uses ${formatBytes(s.data!)}'
                  : 'Measuring local storage…',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        FutureBuilder<List<DataRow>>(
          future: store.db.rawQuery(
            'SELECT type,COUNT(*) AS count,COALESCE(SUM(size),0) AS bytes FROM materials WHERE deletedUntil IS NULL GROUP BY type',
          ),
          builder: (context, snapshot) => Column(
            children: [
              for (final row in snapshot.data ?? [])
                PressScale(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 10,
                    ),
                    leading: const SketchIcon(Sketch.folder),
                    title: Text(
                      row['type'] == 'pdf'
                          ? 'PDFs'
                          : row['type'] == 'image'
                          ? 'Screenshots'
                          : 'Notes',
                    ),
                    subtitle: Text(countLabel(row['count'] as int, 'item')),
                    trailing: Text(formatBytes(row['bytes'] as int)),
                  ),
                ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Remove an imported copy from Studli to free space. The original file stays where it was selected from.',
          ),
        ),
        FutureBuilder<int>(
          future: PlatformBridge.freeSpace(store.root.path),
          builder: (context, s) => s.hasData
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '${formatBytes(s.data!)} available on this phone',
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );
}

class AboutPage extends StatelessWidget {
  final LibraryStore store;
  const AboutPage({super.key, required this.store});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('About')),
    body: ListView(
      children: [
        const PageHeading('A little about Studli.'),
        const Center(child: StoryArt('screen-01-0', height: 100)),
        const Center(
          child: Text(
            'Studli',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
        ),
        const Center(child: Text('Version 1.0.0')),
        const SizedBox(height: 20),
        PressScale(
          child: ListTile(
            title: const Text('Privacy'),
            subtitle: const Text('Your files stay on this phone'),
            trailing: const SketchIcon(Sketch.arrow),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PrivacyPage()),
            ),
          ),
        ),
        PressScale(
          child: ListTile(
            title: const Text('Open-source licences'),
            subtitle: const Text('View acknowledgements'),
            trailing: const SketchIcon(Sketch.arrow),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Studli',
              applicationVersion: '1.0.0',
            ),
          ),
        ),
        PressScale(
          child: ListTile(
            title: const Text('What’s new'),
            subtitle: const Text('See version notes'),
            trailing: const SketchIcon(Sketch.arrow),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => Scaffold(
                  appBar: AppBar(title: const Text('What’s new')),
                  body: ListView(
                    children: [
                      const PageHeading(
                        'A few useful changes.',
                        subtitle: 'Studli 1.0',
                      ),
                      const StudyArt(),
                      for (final e in [
                        (
                          'Search by words',
                          'Find passages inside your saved PDFs.',
                        ),
                        (
                          'Save screenshots',
                          'Send images straight to a subject.',
                        ),
                        (
                          'Local backup reminders',
                          'A gentle nudge, only if you want one.',
                        ),
                      ])
                        PressScale(
                          child: ListTile(
                            title: Text(e.$1),
                            subtitle: Text(e.$2),
                          ),
                        ),
                      PressScale(
                        child: TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Back to my library'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Offline and private')),
    body: ListView(
      children: [
        const PageHeading('Still right here.', subtitle: 'Offline mode'),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Your saved files, notes and content search work without internet.',
          ),
        ),
        for (final text in [
          'Open a saved PDF',
          'Search indexed text',
          'Edit a note',
          'Make a local backup',
        ])
          constPrivacyRow(text),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No account, cloud sync, ads or content uploads. Imported files are private copies. English OCR runs on this phone; handwriting and formulas may contain recognition mistakes. Indexing pauses in the background and resumes when reopening. Backups are local, unencrypted files. Keep a copy outside this phone to protect against losing the device. Sharing is always a destination you choose.',
          ),
        ),
      ],
    ),
  );
  Widget constPrivacyRow(String text) => PressScale(
    child: ListTile(
      title: Text(text),
      subtitle: const Text('Available offline'),
      trailing: const SketchIcon(Sketch.check),
    ),
  );
}

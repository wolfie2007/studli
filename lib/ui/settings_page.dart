import 'package:flutter/material.dart' hide DataRow;
import '../core/library_store.dart';
import '../core/indexer.dart';
import '../core/models.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'index_progress_page.dart';
import 'backup_pages.dart';
import 'import_page.dart';
import 'reader_page.dart';
import 'search_page.dart';
import 'widgets_page.dart';
import 'note_editor.dart';
import 'subject_forms.dart';
import 'opening.dart';
import '../features/classroom_sync/classroom_sync_page.dart';
import '../features/timetable/timetable_pages.dart';

export 'index_progress_page.dart';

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
    final domain = store.lastChange?.domain;
    if (domain == null ||
        domain == StoreChangeDomain.library ||
        domain == StoreChangeDomain.generation) {
      dirty = true;
      if (domain == StoreChangeDomain.generation) lastScan = null;
    }
    if (mounted && widget.active) setState(() {});
  }

  @override
  void didUpdateWidget(SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != store) {
      oldWidget.store.removeListener(changed);
      store.addListener(changed);
      dirty = true;
      lastScan = null;
    }
    if (!oldWidget.active && widget.active) dirty = true;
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
      totalsFuture = store.storageTotals();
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
                MaterialPageRoute(
                  builder: (_) => StoragePage(
                    store: store,
                    totals: totalsFuture,
                    bytes: storageFuture,
                  ),
                ),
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
                    // Two scopes, two rows, two names. One number on top of
                    // another read like the library was using twice the space
                    // it was (L8).
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _storageRow(
                          'Library files',
                          snapshot.hasError
                              ? 'Unavailable'
                              : snapshot.hasData
                              ? formatBytes(total)
                              : '\u2026',
                        ),
                        const SizedBox(height: 10),
                        FutureBuilder<int>(
                          future: storageFuture,
                          builder: (context, s) => _storageRow(
                            'Library on disk',
                            s.hasError
                                ? 'Unavailable'
                                : s.hasData
                                ? formatBytes(s.data!)
                                : '\u2026',
                          ),
                        ),
                        if (rows.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            rows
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
              ? 'Never'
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
          '',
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
        const SectionLabel('Schedule'),
        row(
          context,
          'Class schedule',
          '',
          Sketch.calendar,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TimetablePage(store: store)),
          ),
        ),
        const SectionLabel('Google Classroom'),
        row(
          context,
          store.settings['classroomConnected'] == true
              ? 'Classroom sync'
              : 'Connect Google Classroom',
          store.settings['classroomConnected'] == true
              ? store.settings['classroomNeedsReconnect'] == true
                    ? 'Reconnect'
                    : 'Connected'
              : 'Not connected',
          Sketch.classroom,
          () => openClassroom(context),
        ),
        const SectionLabel('Search'),
        _PreferenceSwitch(
          label: 'Typo tolerance',
          icon: Sketch.search,
          value: store.settings['typoTolerance'] != false,
          save: (v) => store.setSetting('typoTolerance', v),
        ),
        row(
          context,
          'Rebuild search index',
          '',
          Sketch.refresh,
          () => rebuild(context),
        ),
        const SectionLabel('App'),
        row(
          context,
          'Home screen widgets',
          '5',
          Sketch.widgets,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WidgetsPage()),
          ),
        ),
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
          Sketch.motion,
          () => choose(
            context,
            'Motion',
            ['system', 'reduced'],
            store.motion,
            (v) => store.setSetting('motion', v),
          ),
        ),
        _PreferenceSwitch(
          label: 'Haptics',
          icon: Sketch.haptics,
          value: store.settings['haptics'] != false,
          save: (v) => store.setSetting('haptics', v),
        ),
        _PreferenceSwitch(
          label: 'Lighter effects',
          icon: Sketch.effects,
          value: store.settings['motionTier'] == 'lite',
          save: (v) => store.setSetting('motionTier', v ? 'lite' : 'full'),
        ),
        row(
          context,
          'Your name',
          store.profile['name'] as String? ?? '',
          Sketch.person,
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
          '',
          Sketch.offline,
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
          child: InkWell(
            onTap: tap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth < 320 ||
                      MediaQuery.textScalerOf(context).scale(15) > 21;
                  final theme = Theme.of(context);
                  final titleText = Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                    ),
                  );
                  final valueText = _ChangingValue(
                    value: value,
                    child: Text(
                      value,
                      textAlign: stacked ? TextAlign.start : TextAlign.end,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        SketchIcon(icon, size: 24),
                        const SizedBox(width: 16),
                        Expanded(
                          child: stacked && value.isNotEmpty
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    titleText,
                                    const SizedBox(height: 2),
                                    valueText,
                                  ],
                                )
                              : titleText,
                        ),
                        if (!stacked && value.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: valueText,
                          ),
                        ],
                        const SizedBox(width: 8),
                        const SketchIcon(Sketch.arrow, size: 20),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const Divider(),
      ],
    ),
  );

  Future<void> openClassroom(BuildContext context) async {
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClassroomSyncPage(store: store, indexer: indexer),
      ),
    );
  }

  Future<void> choose(
    BuildContext context,
    String label,
    List<String> choices,
    String selected,
    Future<void> Function(String) save,
  ) async {
    final value = await sheet<String>(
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
                  selected: choice == selected,
                  trailing: choice == selected
                      ? const SketchIcon(Sketch.check)
                      : null,
                  onTap: () => Navigator.pop(rowContext, choice),
                ),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (value == null || value == selected || !context.mounted) return;
    try {
      await save(value);
    } catch (error) {
      if (context.mounted) feedback(context, readableError(error));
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
                      if (!context.mounted ||
                          ModalRoute.isCurrentOf(context) != true) {
                        return;
                      }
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
    await store.rebuildIndex();
    indexer?.paused = false;
    indexer?.kick();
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
    await sheet<void>(context, _ProfileSheet(store: store));
  }
}

class _PreferenceSwitch extends StatefulWidget {
  const _PreferenceSwitch({
    required this.label,
    required this.icon,
    required this.value,
    required this.save,
  });
  final String label;
  final Sketch icon;
  final bool value;
  final Future<void> Function(bool) save;

  @override
  State<_PreferenceSwitch> createState() => _PreferenceSwitchState();
}

class _PreferenceSwitchState extends State<_PreferenceSwitch> {
  bool? pending;
  int revision = 0;

  Future<void> change(bool next) async {
    // The store serializes writes. Keep the latest gesture visible while
    // earlier commits are still notifying the Settings page.
    final request = ++revision;
    setState(() => pending = next);
    try {
      await widget.save(next);
    } catch (error) {
      if (mounted && revision == request) {
        feedback(context, readableError(error));
      }
    } finally {
      if (mounted && revision == request) setState(() => pending = null);
    }
  }

  @override
  Widget build(BuildContext context) => PressScale(
    child: SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      secondary: SketchIcon(widget.icon),
      title: Text(widget.label),
      value: pending ?? widget.value,
      onChanged: change,
    ),
  );
}

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({required this.store});
  final LibraryStore store;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late final input = TextEditingController(
    text: widget.store.profile['name'] as String? ?? '',
  );
  bool saving = false;
  String? error;

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.store.saveProfile({
        ...widget.store.profile,
        'name': input.text,
      });
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = readableError(e);
        });
      }
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      sheetHeader(context, 'Your name'),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          children: [
            TextField(
              controller: input,
              readOnly: saving,
              maxLength: 60,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => save(),
              decoration: InputDecoration(
                labelText: 'Name',
                errorText: error,
                errorMaxLines: 3,
              ),
            ),
            const Text('This stays on your phone. No account.'),
            const SizedBox(height: 20),
            PressScale(
              child: FilledButton(
                onPressed: saving ? null : save,
                child: const Text('Save'),
              ),
            ),
            SizedBox(height: 2, child: saving ? const DelayedLoader() : null),
          ],
        ),
      ),
    ],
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
    appBar: AppBar(),
    body: ListView(
      children: [
        const PageHeading('Offline library.'),
        const StoryArt('screen-68-0', height: 140),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Saved files, notes and search work without internet.'),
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
              trailing: const SketchIcon(Sketch.arrow, size: 20),
              onTap: action.$3,
            ),
          ),
      ],
    ),
  );
}

class _ChangingValue extends StatelessWidget {
  const _ChangingValue({required this.value, required this.child});
  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.time(context, Motion.fast),
    reverseDuration: Motion.time(context, Motion.instant),
    layoutBuilder: (current, previous) => Stack(
      alignment: AlignmentDirectional.centerEnd,
      children: [
        for (final old in previous) ExcludeSemantics(child: old),
        ?current,
      ],
    ),
    child: KeyedSubtree(key: ValueKey(value), child: child),
  );
}

Widget _storageRow(String label, String value) => SizedBox(
  width: double.infinity,
  child: Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    children: [
      Text(label),
      _ChangingValue(
        value: value,
        child: Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ],
  ),
);

class StoragePage extends StatefulWidget {
  final LibraryStore store;
  final Future<List<DataRow>>? totals;
  final Future<int>? bytes;
  const StoragePage({super.key, required this.store, this.totals, this.bytes});
  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  late final totals = widget.totals ?? widget.store.storageTotals();
  late final bytes = widget.bytes ?? widget.store.storageBytes();
  late final free = PlatformBridge.freeSpace(widget.store.root.path);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: ListView(
      children: [
        const PageHeading('Storage.'),
        FutureBuilder<List<DataRow>>(
          future: totals,
          builder: (context, snapshot) {
            final rows = snapshot.data ?? [];
            final files = rows.fold<int>(0, (n, r) => n + (r['bytes'] as int));
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _storageRow(
                    'Library files',
                    snapshot.hasError
                        ? 'Unavailable'
                        : snapshot.hasData
                        ? formatBytes(files)
                        : '\u2026',
                  ),
                  const SizedBox(height: 12),
                  FutureBuilder<int>(
                    future: bytes,
                    builder: (context, s) => _storageRow(
                      'Library on disk',
                      s.hasError
                          ? 'Unavailable'
                          : s.hasData
                          ? formatBytes(s.data!)
                          : 'Measuring\u2026',
                    ),
                  ),
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: _storageRow(
                        '${row['type'] == 'pdf'
                            ? 'PDFs'
                            : row['type'] == 'image'
                            ? 'Images'
                            : 'Notes'} (${row['count']})',
                        formatBytes(row['bytes'] as int),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Remove an imported copy from Studli to free space. The original file stays where it was selected from.',
          ),
        ),
        FutureBuilder<int>(
          future: free,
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
    appBar: AppBar(),
    body: ListView(
      children: [
        const PageHeading('Studli', subtitle: 'Version 1.0.0'),
        const Center(child: StudliMark(size: 100)),
        const SizedBox(height: 20),
        PressScale(
          child: ListTile(
            title: const Text('Privacy'),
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
            trailing: const SketchIcon(Sketch.arrow),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => Scaffold(
                  appBar: AppBar(),
                  body: ListView(
                    children: [
                      const PageHeading('What’s new.'),
                      StudyArt(),
                      const ListTile(title: Text('Full-text search')),
                      const ListTile(title: Text('Screenshot import')),
                      const ListTile(title: Text('Backup reminders')),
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
    appBar: AppBar(),
    body: ListView(
      children: [
        const PageHeading('Offline and private.'),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Saved files, notes and search work without internet.'),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('No account, cloud sync, ads or uploads.'),
              SizedBox(height: 8),
              Text(
                'Imported files are private copies. OCR runs on this phone; handwriting and formulas may be misread.',
              ),
              SizedBox(height: 8),
              Text(
                'Backups are local and unencrypted. Keep them somewhere only you can reach.',
              ),
              SizedBox(height: 8),
              Text('Android backup and device transfer are off.'),
            ],
          ),
        ),
      ],
    ),
  );
}

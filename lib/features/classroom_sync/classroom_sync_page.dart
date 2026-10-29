import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart' hide DataRow;
import '../../core/indexer.dart';
import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../core/platform_bridge.dart';
import '../../ui/design.dart';
import '../../ui/library_shell.dart' show MaterialsList, addMenu;
import '../../ui/reader_page.dart';
import 'classroom_controller.dart';
import 'classroom_models.dart';

Future<bool> showClassroomConnectSheet(
  BuildContext context,
  LibraryStore store,
) async {
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ClassroomSyncPage(store: store)),
  );
  return store.settings['classroomConnected'] == true;
}

String classroomTime(int? value) {
  if (value == null) return 'Not checked yet';
  final time = DateTime.fromMillisecondsSinceEpoch(value);
  final age = DateTime.now().difference(time);
  if (age.inMinutes < 1) return 'Checked just now';
  if (age.inHours < 1) return 'Checked ${age.inMinutes} min ago';
  return 'Checked ${time.day}/${time.month} at ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

String _bytes(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
RemoteAttachment? _metadata(Map<String, Object?> row) {
  try {
    return RemoteAttachment.fromMap(
      Map<String, Object?>.from(
        jsonDecode(row['latestMetadata'] as String) as Map,
      ),
    );
  } catch (_) {
    return null;
  }
}

bool _changed(Map<String, Object?> row) =>
    row['status'] == 'done' && row['hasUpdate'] == 1;
bool _newer(Map<String, Object?> row) {
  if (row['eventAt'] != null) return false;
  final latest = _metadata(row);
  if (latest == null || row['status'] != 'done') return false;
  if (latest.md5Checksum != null && row['md5Checksum'] != null) {
    return latest.md5Checksum != row['md5Checksum'];
  }
  return latest.modifiedTime != null &&
      row['modifiedTime'] != null &&
      latest.modifiedTime!.millisecondsSinceEpoch >
          (row['modifiedTime'] as int);
}

bool _needsAttention(Map<String, Object?> row) =>
    row['deletedByUser'] != 1 &&
    (_changed(row) ||
        ['failed', 'unavailable'].contains(row['status']) ||
        (row['error'] != null && row['status'] != 'unsupported'));
String _outcome(Map<String, Object?> row) {
  if (row['deletedByUser'] == 1) return 'Removed by you';
  if (_changed(row)) return 'New version available';
  if (row['sourceMissing'] == 1) {
    return row['localDocId'] == null
        ? 'No longer in Classroom'
        : 'Source removed · Saved copy kept';
  }
  final item = _metadata(row);
  if (item != null && !item.isFile) {
    return item.kind == 'post' ? item.sourceKind : 'Open in Google';
  }
  return switch (row['status']) {
    'done' =>
      _newer(row)
          ? 'Saved offline · Newer source version kept'
          : 'Saved offline',
    'pending' => 'Ready to save',
    'downloading' => 'Saving',
    'failed' => 'Couldn’t save · Retry',
    'unavailable' => 'Cannot download',
    'unsupported' => 'Open at source · Unsupported format',
    _ => 'Not saved yet',
  };
}

Future<void> _openWeb(BuildContext context, String? url) async {
  if (url == null) {
    feedback(
      context,
      'This older entry has no source link. Check the course to refresh it.',
    );
    return;
  }
  try {
    await PlatformBridge.openWeb(url);
  } catch (error) {
    if (context.mounted) feedback(context, readableError(error));
  }
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await studliDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
        actions: [
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
          ),
          PressScale(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ),
        ],
      ),
    ) ==
    true;

ThemeData _classroomTheme(BuildContext context) {
  final theme = Theme.of(context);
  const compact = EdgeInsets.symmetric(horizontal: 14, vertical: 8);
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  return theme.copyWith(
    filledButtonTheme: FilledButtonThemeData(
      style: (theme.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(compact),
        shape: const WidgetStatePropertyAll(shape),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: (theme.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(compact),
        shape: const WidgetStatePropertyAll(shape),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: (theme.textButtonTheme.style ?? const ButtonStyle()).copyWith(
        padding: const WidgetStatePropertyAll(compact),
      ),
    ),
  );
}

class _ClassroomScaffold extends StatelessWidget {
  const _ClassroomScaffold({
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
  });
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  @override
  Widget build(BuildContext context) => Theme(
    data: _classroomTheme(context),
    child: Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: bottomNavigationBar,
    ),
  );
}

class _Actions extends StatelessWidget {
  final List<Widget> children;
  const _Actions({required this.children});
  @override
  Widget build(BuildContext context) => Theme(
    data: _classroomTheme(context),
    child: Wrap(spacing: 8, runSpacing: 8, children: children),
  );
}

class _Notice extends StatelessWidget {
  final String text;
  final Widget? action;
  final bool error;
  const _Notice(this.text, {this.action, this.error = false});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: error ? colors.errorContainer : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(
              color: error ? colors.onErrorContainer : colors.onSurface,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 8), action!],
        ],
      ),
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  final ClassroomSyncController controller;
  const _ErrorNotice(this.controller);
  @override
  Widget build(BuildContext context) => controller.error == null
      ? const SizedBox.shrink()
      : _Notice(classroomError(controller.error!), error: true);
}

class ClassroomSyncPage extends StatefulWidget {
  final LibraryStore store;
  final LibraryIndexer? indexer;
  final ClassroomSyncController? controller;
  const ClassroomSyncPage({
    super.key,
    required this.store,
    this.indexer,
    this.controller,
  });
  @override
  State<ClassroomSyncPage> createState() => _ClassroomSyncPageState();
}

class _ClassroomSyncPageState extends State<ClassroomSyncPage>
    with WidgetsBindingObserver {
  late final controller =
      widget.controller ?? ClassroomSyncController.shared(widget.store);
  late final indexer =
      widget.indexer ??
      (LibraryIndexer(widget.store, startupDeferred: true)..paused = true);
  bool archived = false, unavailable = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.controller == null) controller.release();
    if (widget.indexer == null) unawaited(indexer.shutdown());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !controller.busy) {
      unawaited(widget.store.refreshSettings().then((_) => controller.load()));
    }
  }

  Future<void> connect() async {
    await controller.connect();
    if (mounted &&
        controller.connected &&
        controller.error == null &&
        !controller.courses.any((c) => c.enabled)) {
      await chooseCourses();
    }
  }

  Future<void> chooseCourses() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => _CourseSelection(controller: controller)),
  );
  void course(LinkedClassroomCourse linked) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => _CoursePage(
        controller: controller,
        courseId: linked.course.id,
        indexer: indexer,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => _ClassroomScaffold(
      appBar: AppBar(
        title: const Text('Google Classroom'),
        actions: [
          PressScale(
            child: IconButton(
              tooltip: 'Google account',
              icon: const SketchIcon(Sketch.person),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => _AccountPage(controller: controller),
                ),
              ),
            ),
          ),
        ],
      ),
      body: controller.loading
          ? const Center(child: CircularProgressIndicator())
          : !controller.connected
          ? _welcome()
          : _home(),
    ),
  );
  Widget _welcome() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const StoryArt('studli-classroom-onboarding', height: 220),
      Text(
        'Connect your account.',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 16),
      const Text('Save PDFs, images and Google Docs for offline study.'),
      const SizedBox(height: 12),
      const Text('Studli never uploads, changes or submits your work.'),
      _ErrorNotice(controller),
      const SizedBox(height: 24),
      PressScale(
        child: FilledButton(
          onPressed: controller.busy ? null : connect,
          child: Text(
            controller.busy ? 'Connecting…' : 'Connect Google Classroom',
          ),
        ),
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Using a university account?'),
        children: const [
          Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
              'Use the Android profile with your account. If your university blocks third-party apps, its administrator must allow Studli; a work profile may be needed.',
            ),
          ),
        ],
      ),
    ],
  );
  Widget _home() {
    final chosen = controller.courses
        .where((c) => c.enabled && c.course.courseState == 'ACTIVE')
        .toList();
    final other = controller.courses
        .where((c) => c.course.courseState == 'INACCESSIBLE')
        .toList();
    final attention = controller.items.where(_needsAttention).length;
    final pending = controller.items
        .where((r) => r['status'] == 'pending' && r['deletedByUser'] != 1)
        .length;
    return RefreshIndicator(
      onRefresh: controller.syncAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
        children: [
          Text(
            widget.store.settings['classroomAccountEmail'] as String? ??
                'Reconnect to confirm your account',
          ),
          const SizedBox(height: 20),
          if (widget.store.settings['classroomNeedsReconnect'] == true)
            _Notice(
              'Reconnect to check for new material. Your saved files are safe.',
              action: PressScale(
                child: FilledButton(
                  onPressed: controller.busy ? null : connect,
                  child: const Text('Reconnect account'),
                ),
              ),
            ),
          Text(
            chosen.isEmpty
                ? 'No courses yet.'
                : attention > 0
                ? '$attention ${attention == 1 ? 'item needs' : 'items need'} you.'
                : pending > 0
                ? '$pending files ready to review.'
                : 'Up to date.',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (chosen.isEmpty) ...[
            const SizedBox(height: 8),
            const Text('Add a course to review its files.'),
          ],
          const SizedBox(height: 16),
          _Actions(
            children: [
              if (chosen.isNotEmpty)
                PressScale(
                  child: FilledButton.icon(
                    onPressed: controller.busy ? null : controller.syncAll,
                    icon: const SketchIcon(Sketch.refresh, size: 20),
                    label: const Text('Check for new files'),
                  ),
                ),
              PressScale(
                child: OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ClassroomSyncDetailsPage(
                        store: widget.store,
                        controller: controller,
                        indexer: indexer,
                      ),
                    ),
                  ),
                  child: Text(
                    attention > 0
                        ? 'Activity · $attention need you'
                        : 'Activity',
                  ),
                ),
              ),
            ],
          ),
          _JobNotice(controller),
          _ErrorNotice(controller),
          const SizedBox(height: 20),
          for (final linked in chosen) _courseRow(linked),
          const SizedBox(height: 12),
          PressScale(
            child: OutlinedButton.icon(
              onPressed: controller.busy ? null : chooseCourses,
              icon: const SketchIcon(Sketch.add, size: 20),
              label: const Text('Add courses'),
            ),
          ),
          if (controller.courses.isEmpty)
            _Notice(
              'No student courses found for this account. Try another account or refresh the list.',
              action: PressScale(
                child: TextButton(
                  onPressed: controller.busy ? null : controller.refreshCourses,
                  child: const Text('Refresh courses'),
                ),
              ),
            ),
          if (controller.archivedCourses.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Archived courses (${controller.archivedCourses.length})',
              ),
              onExpansionChanged: (value) => setState(() => archived = value),
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Saved files stay.'),
                ),
                if (archived)
                  for (final linked in controller.archivedCourses)
                    _courseRow(linked),
              ],
            ),
          if (other.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('No longer available (${other.length})'),
              onExpansionChanged: (value) =>
                  setState(() => unavailable = value),
              children: [
                if (unavailable)
                  for (final linked in other) _courseRow(linked),
              ],
            ),
        ],
      ),
    );
  }

  Widget _courseRow(LinkedClassroomCourse linked) {
    final rows = controller.items
        .where((r) => r['courseId'] == linked.course.id)
        .toList();
    final saved = rows
        .where((r) => r['status'] == 'done' && r['deletedByUser'] != 1)
        .length;
    final pending = rows
        .where((r) => r['status'] == 'pending' && r['deletedByUser'] != 1)
        .length;
    final attention = rows.where(_needsAttention).length;
    final destination = controller.subjects
        .where((s) => s.id == linked.subjectId)
        .firstOrNull;
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          title: Text(
            linked.course.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              [
                if (linked.course.section.isNotEmpty) linked.course.section,
                '$saved saved${pending > 0 ? ' · $pending ready to save' : ''}${attention > 0 ? ' · $attention need you' : ''}',
                destination == null
                    ? 'Choose a destination'
                    : 'Saves to ${destination.label}',
                linked.autoSave
                    ? 'Automatic saving on'
                    : 'Automatic saving off',
                classroomTime(linked.lastSync),
              ].join('\n'),
            ),
          ),
          trailing: const SketchIcon(Sketch.arrow),
          onTap: () => course(linked),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

class _JobNotice extends StatelessWidget {
  final ClassroomSyncController controller;
  const _JobNotice(this.controller);
  @override
  Widget build(BuildContext context) {
    if (!controller.busy) return const SizedBox.shrink();
    final progress = controller.progress;
    final course = controller.courses
        .where((c) => c.course.id == progress.courseId)
        .firstOrNull;
    final colors = Theme.of(context).colorScheme;
    final phaseLabel = controller.phase == ClassroomSyncPhase.syncing
        ? 'Saving ${progress.completed} of ${progress.total}'
        : 'Checking material…';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            course?.course.name ?? 'Classroom',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(phaseLabel, style: TextStyle(color: colors.onSurface)),
          const SizedBox(height: 4),
          Text(
            progress.currentTitle ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          if (progress.bytes > 0) ...[
            const SizedBox(height: 4),
            Text(
              _bytes(progress.bytes),
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
          PressScale(
            child: TextButton(
              onPressed: controller.stop,
              child: const Text('Stop · Keep saved files'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CourseSelection extends StatefulWidget {
  final ClassroomSyncController controller;
  const _CourseSelection({required this.controller});
  @override
  State<_CourseSelection> createState() => _CourseSelectionState();
}

class _CourseSelectionState extends State<_CourseSelection> {
  final selected = <String>{};
  String query = '';
  bool archived = false;
  ClassroomSyncController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.refreshCourses());
    });
  }

  Future<void> next() async {
    for (final id in selected) {
      final course = c.courses.firstWhere((course) => course.course.id == id);
      if (!course.enabled) {
        await c.setEnabled(course, true);
        if (c.error != null) return;
      }
    }
    if (!mounted) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _ReviewPage(controller: c, courseIds: selected.toList()),
      ),
    );
    if (mounted && saved == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final courses = c.courses
          .where(
            (course) =>
                course.course.courseState != 'INACCESSIBLE' &&
                (archived || course.course.courseState == 'ACTIVE') &&
                normalize(
                  '${course.course.name} ${course.course.section} ${course.course.teacherName}',
                ).contains(normalize(query)),
          )
          .toList();
      return _ClassroomScaffold(
        appBar: AppBar(title: const Text('Choose courses')),
        bottomNavigationBar: _BottomAction(
          label: 'Continue · ${selected.length} courses',
          onPressed: selected.isEmpty || c.busy ? null : next,
        ),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              c.store.settings['classroomAccountEmail'] as String? ??
                  'Your Google account',
            ),
            const SizedBox(height: 12),
            const Text('Nothing downloads until you approve files.'),
            const SizedBox(height: 16),
            TextField(
              onChanged: (value) => setState(() => query = value),
              decoration: const InputDecoration(
                labelText: 'Find a course',
                prefixIcon: SketchIcon(Sketch.search),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include archived courses'),
              value: archived,
              onChanged: (value) => setState(() => archived = value),
            ),
            _ErrorNotice(c),
            if (c.busy) const LinearProgressIndicator(),
            if (courses.isEmpty && !c.busy)
              const _Notice(
                'No matching courses. Clear your search, include archived courses, or check your account.',
              ),
            for (final course in courses)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(course.course.name),
                subtitle: Text(
                  [
                    course.course.section,
                    course.course.teacherName,
                    if (course.enabled) 'Already added',
                  ].where((v) => v.isNotEmpty).join(' · '),
                ),
                value: selected.contains(course.course.id),
                onChanged: c.busy
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          selected.add(course.course.id);
                        } else {
                          selected.remove(course.course.id);
                        }
                      }),
              ),
          ],
        ),
      );
    },
  );
}

class _BottomAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const _BottomAction({required this.label, required this.onPressed});
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: PressScale(
        child: FilledButton(
          onPressed: onPressed,
          child: Text(label, textAlign: TextAlign.center),
        ),
      ),
    ),
  );
}

class _ReviewPage extends StatefulWidget {
  final ClassroomSyncController controller;
  final List<String> courseIds;
  const _ReviewPage({required this.controller, required this.courseIds});
  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<_ReviewPage> {
  ClassroomSyncController get c => widget.controller;
  final plans = <String, SyncPlan>{};
  bool loading = true, saving = false;
  bool finished = false;
  int savedCount = 0, failedCount = 0;
  String? message;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(review());
    });
  }

  Future<void> review() async {
    setState(() {
      loading = true;
      message = null;
    });
    plans.clear();
    for (final id in widget.courseIds) {
      if (!mounted) return;
      final course = c.courses
          .where((course) => course.course.id == id)
          .firstOrNull;
      if (course == null) continue;
      final plan = await c.preview(course);
      if (plan == null) break;
      plans[id] = plan;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> save() async {
    setState(() => saving = true);
    for (final id in widget.courseIds) {
      final course = c.courses.firstWhere((course) => course.course.id == id);
      await c.sync(course, confirmFirstSync: true, approvedPlan: plans[id]);
      if (!mounted) return;
      if (c.wasCanceled) {
        setState(() {
          saving = false;
          message =
              'Downloads stopped. Files already saved are kept. Remaining courses were not started.';
        });
        return;
      }
      if (c.error != null || c.phase == ClassroomSyncPhase.storageLow) {
        setState(() {
          saving = false;
          message = c.phase == ClassroomSyncPhase.storageLow
              ? 'Storage is low. Free some space before trying again.'
              : classroomError(c.error!);
        });
        return;
      }
      savedCount += c.progress.saved;
      failedCount += c.progress.failed;
    }
    await c.load();
    if (mounted) {
      setState(() {
        saving = false;
        finished = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final total = plans.values.fold<int>(0, (n, p) => n + p.fileCount);
      final bytes = plans.values.fold<int>(0, (n, p) => n + p.knownBytes);
      final unknown = plans.values.fold<int>(
        0,
        (n, p) => n + p.unknownSizeCount,
      );
      final ready =
          !loading &&
          plans.length == widget.courseIds.length &&
          c.error == null;
      return _ClassroomScaffold(
        appBar: AppBar(title: const Text('Review files')),
        bottomNavigationBar: _BottomAction(
          label: finished
              ? 'Done'
              : saving
              ? 'Saving…'
              : total > 0
              ? 'Save $total ${total == 1 ? 'file' : 'files'}'
              : 'Finish review',
          onPressed: finished
              ? () => Navigator.pop(context, true)
              : !ready || c.busy || saving
              ? null
              : save,
        ),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              c.store.settings['classroomAccountEmail'] as String? ??
                  'Your Google account',
            ),
            const SizedBox(height: 20),
            Text(
              finished
                  ? '$savedCount ${savedCount == 1 ? 'file' : 'files'} saved${failedCount > 0 ? ' · $failedCount ${failedCount == 1 ? 'needs' : 'need'} you' : ''}.'
                  : loading
                  ? 'Checking your courses…'
                  : '$total ${total == 1 ? 'file' : 'files'} can be saved.',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            if (finished) ...[
              const Text('Problems appear in Classroom activity.'),
              if (failedCount > 0)
                PressScale(
                  child: OutlinedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ClassroomSyncDetailsPage(
                          store: c.store,
                          controller: c,
                        ),
                      ),
                    ),
                    child: const Text('Review problems'),
                  ),
                ),
              for (final id in widget.courseIds)
                Builder(
                  builder: (context) {
                    final course = c.courses.firstWhere(
                      (v) => v.course.id == id,
                    );
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Automatically save new files · ${course.course.name}',
                      ),
                      subtitle: const Text(
                        'On unmetered networks when Android allows.',
                      ),
                      value: course.autoSave,
                      onChanged: c.busy || course.course.courseState != 'ACTIVE'
                          ? null
                          : (value) => c.setAutoSave(course, value),
                    );
                  },
                ),
            ],
            if (!finished) ...[
              Text(
                bytes == 0 && unknown > 0
                    ? '$unknown ${unknown == 1 ? 'file size' : 'file sizes'} unknown'
                    : 'About ${_bytes(bytes)}${unknown > 0 ? ' · $unknown unknown' : ''}',
              ),
              const SizedBox(height: 8),
              const Text('Uses your current connection. Saved files are kept.'),
            ],
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: LinearProgressIndicator(),
              ),
            if (message != null) _Notice(message!),
            _ErrorNotice(c),
            _JobNotice(c),
            if (c.error != null && !c.busy)
              PressScale(
                child: TextButton(
                  onPressed: review,
                  child: const Text('Check again and update review'),
                ),
              ),
            for (final id in widget.courseIds)
              if (plans[id] != null) ...[
                const SizedBox(height: 20),
                _Destination(
                  controller: c,
                  courseId: id,
                  canChange: !saving && !loading && !finished,
                ),
                if (!finished)
                  ExpansionTile(
                    initiallyExpanded: widget.courseIds.length == 1,
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      c.courses
                          .firstWhere((course) => course.course.id == id)
                          .course
                          .name,
                    ),
                    subtitle: Text(
                      '${plans[id]!.fileCount} to save · ${plans[id]!.alreadyKnown.length + plans[id]!.changedSnapshots.length} already saved · ${plans[id]!.unsupported.length + plans[id]!.unavailable.length} source-only or unavailable',
                    ),
                    children: [
                      for (final item in plans[id]!.changedSnapshots)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.title),
                          subtitle: const Text(
                            'New version available. Current copy kept.',
                          ),
                        ),
                      for (final item in plans[id]!.alreadyKnown)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.title),
                          subtitle: const Text('Already saved'),
                        ),
                      for (final item in [
                        ...plans[id]!.downloads,
                        ...plans[id]!.contentDuplicates.values.map(
                          (d) => d.attachment,
                        ),
                      ])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.title),
                          subtitle: Text(
                            item.exportsPdf
                                ? 'PDF'
                                : '${item.sourceKind} · ${item.size == null ? 'Saved size unknown' : _bytes(item.size!)}',
                          ),
                        ),
                      for (final item in [
                        ...plans[id]!.unsupported,
                        ...plans[id]!.unavailable,
                      ])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.title),
                          subtitle: Text(
                            item.isFile
                                ? 'Cannot save this format or download is restricted'
                                : 'Open at source',
                          ),
                          onTap: () =>
                              _openWeb(context, item.url ?? item.postUrl),
                        ),
                      if (plans[id]!.hydrationFailures.isNotEmpty)
                        _Notice(
                          '${plans[id]!.hydrationFailures.length} items could not be checked. They will be reported in Activity.',
                          error: true,
                        ),
                    ],
                  ),
              ],
          ],
        ),
      );
    },
  );
}

class _Destination extends StatelessWidget {
  final ClassroomSyncController controller;
  final String courseId;
  final bool canChange;
  const _Destination({
    required this.controller,
    required this.courseId,
    this.canChange = true,
  });
  @override
  Widget build(BuildContext context) {
    final course = controller.courses.firstWhere(
      (c) => c.course.id == courseId,
    );
    return FutureBuilder<List<Subject>>(
      future: controller.store.subjects(),
      builder: (context, snapshot) {
        final subjects = snapshot.data ?? <Subject>[];
        final subject = subjects
            .where((s) => s.id == course.subjectId)
            .firstOrNull;
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            subject == null
                ? 'Choose a destination'
                : 'Saves to ${subject.label}',
          ),
          trailing: const SketchIcon(Sketch.arrow),
          onTap: !canChange || controller.busy
              ? null
              : () async {
                  final id = await sheet<String>(
                    context,
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        sheetHeader(context, 'Save into subject'),
                        for (final s in subjects)
                          ListTile(
                            title: Text(s.label),
                            trailing: s.id == course.subjectId
                                ? const SketchIcon(Sketch.check)
                                : null,
                            onTap: () => Navigator.pop(context, s.id),
                          ),
                      ],
                    ),
                  );
                  if (id == null ||
                      !context.mounted ||
                      id == course.subjectId) {
                    return;
                  }
                  final count = controller.items
                      .where(
                        (r) =>
                            r['courseId'] == courseId &&
                            r['localDocId'] != null &&
                            r['deletedByUser'] != 1,
                      )
                      .length;
                  if (count > 0 &&
                      !await _confirm(
                        context,
                        'Save into another subject?',
                        'Your $count saved files stay in the original subject. Studli creates or reuses copies in the new subject, using additional storage. Original bookmarks stay with the originals.',
                        'Use this subject',
                      )) {
                    return;
                  }
                  await controller.mapSubject(course, id);
                },
        );
      },
    );
  }
}

class _CoursePage extends StatefulWidget {
  final ClassroomSyncController controller;
  final String courseId;
  final LibraryIndexer indexer;
  const _CoursePage({
    required this.controller,
    required this.courseId,
    required this.indexer,
  });
  @override
  State<_CoursePage> createState() => _CoursePageState();
}

class _CoursePageState extends State<_CoursePage> {
  String query = '';
  bool removed = false;
  ClassroomSyncController get c => widget.controller;
  Future<void> review(LinkedClassroomCourse course) async {
    if (!course.enabled) {
      await c.setEnabled(course, true);
      if (c.error != null) return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _ReviewPage(controller: c, courseIds: [course.course.id]),
      ),
    );
  }

  Future<void> subject(LinkedClassroomCourse course) async {
    final subjects = await c.store.subjects();
    final subject = subjects.where((s) => s.id == course.subjectId).firstOrNull;
    if (!mounted || subject == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ClassroomScaffold(
          body: SafeArea(
            child: MaterialsList(
              store: c.store,
              indexer: widget.indexer,
              subject: subject,
              onAdd: ({subjectId}) => addMenu(
                context,
                c.store,
                widget.indexer,
                subjectId: subjectId,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final course = c.courses
          .where((course) => course.course.id == widget.courseId)
          .firstOrNull;
      if (course == null) {
        return _ClassroomScaffold(
          appBar: AppBar(title: const Text('Course')),
          body: const Center(
            child: Text('This account no longer has this course.'),
          ),
        );
      }
      final rows = c.items
          .where(
            (r) =>
                r['courseId'] == widget.courseId &&
                (removed ? r['deletedByUser'] == 1 : r['deletedByUser'] != 1) &&
                normalize(
                  '${r['remoteTitle'] ?? r['title']} ${_metadata(r)?.postTitle ?? ''}',
                ).contains(normalize(query)),
          )
          .toList();
      return _ClassroomScaffold(
        appBar: AppBar(
          title: Text(course.course.name),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Course options',
              onSelected: (value) async {
                if (value == 'removed') setState(() => removed = !removed);
                if (value == 'remove' &&
                    await _confirm(
                      context,
                      'Remove this course?',
                      'Saved files stay. Automatic saving stops; removed files stay excluded if you add this course again.',
                      'Remove course',
                    )) {
                  await c.setAutoSave(course, false);
                  await c.setEnabled(course, false);
                  if (context.mounted) Navigator.pop(context);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'removed',
                  child: Text(removed ? 'Show material' : 'Files you removed'),
                ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Remove course'),
                ),
              ],
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () => c.checkCourse(course),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                [
                  course.course.teacherName,
                  course.course.section,
                ].where((v) => v.isNotEmpty).join(' · '),
              ),
              _Destination(controller: c, courseId: course.course.id),
              _Actions(
                children: [
                  if (course.subjectId != null)
                    PressScale(
                      child: OutlinedButton(
                        onPressed: () => subject(course),
                        child: const Text('Open subject'),
                      ),
                    ),
                  PressScale(
                    child: TextButton(
                      onPressed: () =>
                          _openWeb(context, 'https://classroom.google.com/'),
                      child: const Text('Open Classroom'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (course.course.courseState == 'INACCESSIBLE')
                const _Notice(
                  'This account no longer has access. Your downloaded files stay in Studli.',
                )
              else
                PressScale(
                  child: FilledButton(
                    onPressed: c.busy ? null : () => review(course),
                    child: Text(
                      course.firstSyncConfirmed
                          ? 'Review new files'
                          : 'Review and save files',
                    ),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Automatically save new files'),
                subtitle: Text(
                  course.course.courseState == 'ARCHIVED'
                      ? 'Archived courses can be saved by hand.'
                      : !course.firstSyncConfirmed
                      ? 'Save this course once to enable automatic saving.'
                      : 'Checks on unmetered networks when Android allows.',
                ),
                value: course.autoSave,
                onChanged:
                    c.busy ||
                        !course.firstSyncConfirmed ||
                        !course.enabled ||
                        course.course.courseState != 'ACTIVE'
                    ? null
                    : (value) => c.setAutoSave(course, value),
              ),
              Text(classroomTime(course.lastSync)),
              if (course.error != null) _Notice(course.error!, error: true),
              _ErrorNotice(c),
              _JobNotice(c),
              const SizedBox(height: 24),
              Text(
                removed ? 'Files you removed' : 'Course material',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (value) => setState(() => query = value),
                decoration: const InputDecoration(
                  labelText: 'Find material',
                  prefixIcon: SketchIcon(Sketch.search),
                ),
              ),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                _Notice(
                  removed
                      ? 'Removed files appear here. Restore one to save it again.'
                      : query.isNotEmpty
                      ? 'No matching material.'
                      : 'Check or review this course to see its material.',
                ),
              for (final row in rows)
                _MaterialEntry(
                  controller: c,
                  row: row,
                  indexer: widget.indexer,
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _MaterialEntry extends StatelessWidget {
  final ClassroomSyncController controller;
  final Map<String, Object?> row;
  final LibraryIndexer? indexer;
  const _MaterialEntry({
    required this.controller,
    required this.row,
    this.indexer,
  });
  Future<void> open(BuildContext context) async {
    final id = row['localDocId'] as String?;
    if (id == null || row['deletedByUser'] == 1) {
      await _openWeb(context, _metadata(row)?.url ?? _metadata(row)?.postUrl);
      return;
    }
    final material = await controller.store.item(id);
    if (!context.mounted) return;
    if (material == null ||
        (material.fileId != null &&
            !await controller.store.fileFor(material.fileId!).exists())) {
      if (context.mounted) {
        feedback(
          context,
          'The saved file is missing. Use Download again to repair it.',
        );
      }
      return;
    }
    if (!context.mounted) return;
    final readerIndexer =
        indexer ??
        (LibraryIndexer(controller.store, startupDeferred: true)
          ..paused = true);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReaderPage(
          store: controller.store,
          indexer: readerIndexer,
          item: material,
        ),
      ),
    );
    if (indexer == null) await readerIndexer.shutdown();
  }

  @override
  Widget build(BuildContext context) {
    final item = _metadata(row);
    final course = controller.courses
        .where((c) => c.course.id == row['courseId'])
        .firstOrNull;
    final canRetry =
        item?.isFile == true &&
        row['deletedByUser'] != 1 &&
        row['sourceMissing'] != 1 &&
        ['failed', 'pending'].contains(row['status']);
    final restore = row['deletedByUser'] == 1;
    final history = row['eventAt'] != null;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              (row['remoteTitle'] ?? row['title']) as String,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('${row['courseName'] ?? ''}\n${_outcome(row)}'),
            trailing: SketchIcon(
              row['localDocId'] != null && !restore
                  ? Sketch.arrow
                  : Sketch.external,
              size: 20,
            ),
            onTap: () => open(context),
          ),
          if (item != null && item.postTitle.isNotEmpty)
            Text(item.postTitle, style: Theme.of(context).textTheme.labelLarge),
          if (item != null && item.postBody.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(item.postBody),
            ),
          if (item?.dueDate != null)
            Text('Due ${item!.dueDate} · From Classroom'),
          if (item?.topic != null) Text('Topic · ${item!.topic}'),
          if (item?.published != null)
            Text(
              'Posted ${DateTime.fromMillisecondsSinceEpoch(item!.published!).toLocal().toString().substring(0, 10)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if ((row['occurrences'] as int? ?? 0) > 1)
            Text('Used in ${row['occurrences']} Classroom posts'),
          if (history)
            Text(
              'Recorded ${DateTime.fromMillisecondsSinceEpoch(row['eventAt'] as int).toLocal().toString().substring(0, 16)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (row['error'] != null && !_changed(row))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                row['error'] as String,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          _Actions(
            children: [
              if (!history &&
                  course != null &&
                  !controller.busy &&
                  (canRetry || restore || _newer(row)))
                PressScale(
                  child: TextButton(
                    onPressed: () => controller.actOnFile(
                      course,
                      row['remoteFileId'] as String,
                      restore: restore,
                    ),
                    child: Text(
                      restore
                          ? 'Restore and save'
                          : _newer(row)
                          ? 'Save new version'
                          : 'Retry saving',
                    ),
                  ),
                ),
              if (!history &&
                  course != null &&
                  !controller.busy &&
                  row['status'] == 'done' &&
                  !restore &&
                  item?.isFile == true &&
                  !_newer(row))
                PressScale(
                  child: TextButton(
                    onPressed: () => controller.actOnFile(
                      course,
                      row['remoteFileId'] as String,
                    ),
                    child: const Text('Download again'),
                  ),
                ),
              if (_changed(row))
                PressScale(
                  child: TextButton(
                    onPressed: controller.busy
                        ? null
                        : () => controller.keepVersion(
                            row['courseId'] as String,
                            row['remoteFileId'] as String,
                          ),
                    child: const Text('Keep current version'),
                  ),
                ),
              if (item?.postUrl != null || item?.url != null)
                PressScale(
                  child: TextButton(
                    onPressed: () =>
                        _openWeb(context, item?.postUrl ?? item?.url),
                    child: const Text('Open source'),
                  ),
                ),
              if (!history && row['localDocId'] != null && !restore)
                PressScale(
                  child: TextButton(
                    onPressed: () => versions(context),
                    child: const Text('Saved versions'),
                  ),
                ),
              if (!history && (row['occurrences'] as int? ?? 0) > 1)
                PressScale(
                  child: TextButton(
                    onPressed: () => sources(context),
                    child: const Text('View all source posts'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> versions(BuildContext context) async {
    final versions = await controller.store.db.query(
      'classroom_versions',
      where: 'courseId=? AND remoteFileId=?',
      whereArgs: [row['courseId'], row['remoteFileId']],
      orderBy: 'savedAt DESC',
    );
    if (!context.mounted) return;
    final ids = <String>{
      if (row['localDocId'] is String) row['localDocId'] as String,
      for (final version in versions) version['localDocId'] as String,
    };
    final savedTimes = <String, int?>{
      for (final version in versions)
        version['localDocId'] as String: version['savedAt'] as int?,
      if (row['localDocId'] is String)
        row['localDocId'] as String: row['savedAt'] as int?,
    };
    final chosen = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Saved versions'),
          for (final id in ids)
            ListTile(
              title: Text(
                id == row['localDocId']
                    ? 'Current saved copy'
                    : 'Earlier saved copy',
              ),
              subtitle: Text(
                [
                  if (savedTimes[id] != null)
                    'Saved ${DateTime.fromMillisecondsSinceEpoch(savedTimes[id]!).toLocal().toString().substring(0, 16)}',
                  'Original bookmarks stay with this copy',
                ].join('\n'),
              ),
              onTap: () => Navigator.pop(context, id),
            ),
        ],
      ),
    );
    if (chosen != null && context.mounted) {
      await _MaterialEntry(
        controller: controller,
        row: {...row, 'localDocId': chosen},
        indexer: indexer,
      ).open(context);
    }
  }

  Future<void> sources(BuildContext context) async {
    final sources = await controller.store.db.query(
      'classroom_occurrences',
      where: 'courseId=? AND remoteFileId=?',
      whereArgs: [row['courseId'], row['remoteFileId']],
    );
    if (!context.mounted) return;
    await sheet<void>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Classroom source posts'),
          for (final source in sources)
            Builder(
              builder: (context) {
                final item = RemoteAttachment.fromMap(
                  Map<String, Object?>.from(
                    jsonDecode(source['metadata'] as String) as Map,
                  ),
                );
                return ListTile(
                  title: Text(
                    item.postTitle.isEmpty ? item.sourceKind : item.postTitle,
                  ),
                  subtitle: Text(item.postBody),
                  onTap: () => _openWeb(context, item.postUrl ?? item.url),
                );
              },
            ),
        ],
      ),
    );
  }
}

class ClassroomSyncDetailsPage extends StatefulWidget {
  final LibraryStore store;
  final ClassroomSyncController? controller;
  final LibraryIndexer? indexer;
  const ClassroomSyncDetailsPage({
    super.key,
    required this.store,
    this.controller,
    this.indexer,
  });
  @override
  State<ClassroomSyncDetailsPage> createState() =>
      _ClassroomSyncDetailsPageState();
}

class _ClassroomSyncDetailsPageState extends State<ClassroomSyncDetailsPage> {
  late final c =
      widget.controller ?? ClassroomSyncController.shared(widget.store);
  String filter = 'Needs you';
  @override
  void initState() {
    super.initState();
    if (widget.controller == null) c.load();
  }

  @override
  void dispose() {
    if (widget.controller == null) c.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final rows = (filter == 'Needs you' ? c.items : c.activity)
          .where(
            (r) =>
                filter == 'All' ||
                filter == 'Saved' &&
                    r['status'] == 'done' &&
                    r['deletedByUser'] != 1 ||
                filter == 'Needs you' && _needsAttention(r),
          )
          .toList();
      return _ClassroomScaffold(
        appBar: AppBar(title: const Text('Classroom activity')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final value in ['Needs you', 'Saved', 'All'])
                  PressScale(
                    child: ChoiceChip(
                      label: Text(value),
                      selected: filter == value,
                      onSelected: (_) => setState(() => filter = value),
                    ),
                  ),
              ],
            ),
            _JobNotice(c),
            _ErrorNotice(c),
            if (!c.loading && rows.isEmpty)
              _Notice(
                filter == 'Needs you'
                    ? 'Nothing needs your attention.'
                    : 'No material in this view yet.',
              ),
            for (final row in rows)
              _MaterialEntry(controller: c, row: row, indexer: widget.indexer),
          ],
        ),
      );
    },
  );
}

class _AccountPage extends StatelessWidget {
  final ClassroomSyncController controller;
  const _AccountPage({required this.controller});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => _ClassroomScaffold(
      appBar: AppBar(title: const Text('Google account')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            controller.store.settings['classroomAccountEmail'] as String? ??
                'No confirmed account',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          const Text('Read-only. Saved files stay on this device.'),
          _ErrorNotice(controller),
          const SizedBox(height: 20),
          if (controller.connected) ...[
            PressScale(
              child: OutlinedButton(
                onPressed: controller.busy ? null : controller.connect,
                child: const Text('Reconnect account'),
              ),
            ),
            PressScale(
              child: TextButton(
                onPressed: controller.busy
                    ? null
                    : () async {
                        if (!await _confirm(
                          context,
                          'Switch Google account?',
                          'Downloaded files stay. Course links and removed-file memory reset. You’ll choose courses again.',
                          'Switch account',
                        )) {
                          return;
                        }
                        await controller.disconnect();
                        if (!context.mounted) return;
                        await controller.connect();
                        if (context.mounted && controller.connected) {
                          Navigator.pop(context);
                        }
                      },
                child: const Text('Switch account'),
              ),
            ),
            PressScale(
              child: TextButton(
                onPressed: controller.busy
                    ? null
                    : () async {
                        if (!await _confirm(
                          context,
                          'Disconnect Google Classroom?',
                          'Downloaded files stay. Course links and removed-file memory reset. If Google is unreachable, remove Studli’s access from your Google account too.',
                          'Disconnect',
                        )) {
                          return;
                        }
                        await controller.disconnect();
                        if (context.mounted) Navigator.pop(context);
                      },
                child: const Text('Disconnect Google Classroom'),
              ),
            ),
          ],
          PressScale(
            child: TextButton(
              onPressed: () =>
                  _openWeb(context, 'https://myaccount.google.com/connections'),
              child: const Text('Manage Google permissions'),
            ),
          ),
        ],
      ),
    ),
  );
}

class ClassroomLibraryShortcut extends StatelessWidget {
  final LibraryStore store;
  final LibraryIndexer indexer;
  const ClassroomLibraryShortcut({
    super.key,
    required this.store,
    required this.indexer,
  });

  @override
  Widget build(BuildContext context) =>
      store.settings['classroomConnected'] != true
      ? const SizedBox.shrink()
      : SketchButton(
          Sketch.classroom,
          label: 'Google Classroom',
          size: 20,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ClassroomSyncPage(store: store, indexer: indexer),
            ),
          ),
        );
}

class SubjectClassroomSyncRow extends StatefulWidget {
  final LibraryStore store;
  final Subject subject;
  const SubjectClassroomSyncRow({
    super.key,
    required this.store,
    required this.subject,
  });
  @override
  State<SubjectClassroomSyncRow> createState() =>
      _SubjectClassroomSyncRowState();
}

class _SubjectClassroomSyncRowState extends State<SubjectClassroomSyncRow> {
  late final c = ClassroomSyncController.shared(widget.store);
  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  void dispose() {
    c.release();
    super.dispose();
  }

  Future<void> check(List<LinkedClassroomCourse> courses) async {
    for (final course in courses) {
      if (c.busy) break;
      await c.checkCourse(course);
      if (c.error != null) break;
    }
    if (mounted) {
      feedback(
        context,
        c.error == null
            ? 'Checked ${courses.length} linked courses. Open Classroom to review new files.'
            : classroomError(c.error!),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final courses = c.courses
          .where(
            (course) =>
                course.enabled &&
                course.subjectId == widget.subject.id &&
                course.course.courseState == 'ACTIVE',
          )
          .toList();
      if (courses.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
        child: _Actions(
          children: [
            PressScale(
              child: OutlinedButton.icon(
                onPressed: c.busy ? null : () => check(courses),
                icon: const SketchIcon(Sketch.refresh, size: 20),
                label: Text(
                  c.busy
                      ? 'Checking Classroom…'
                      : 'Check Classroom · ${courses.length}',
                ),
              ),
            ),
            PressScale(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ClassroomSyncPage(store: widget.store),
                  ),
                ),
                child: const Text('Review files'),
              ),
            ),
          ],
        ),
      );
    },
  );
}

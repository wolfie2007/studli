import 'package:flutter/material.dart' hide DataRow;

import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../ui/design.dart';
import '../../ui/import_page.dart' show formatBytes;
import 'classroom_controller.dart';
import 'classroom_models.dart';
import 'sync_repository.dart';

Future<bool> showClassroomConnectSheet(
  BuildContext context,
  LibraryStore store,
) async {
  final controller = ClassroomSyncController(store);
  var connected = false;
  var accountHelp = false;
  await sheet<void>(
    context,
    StatefulBuilder(
      builder: (context, setState) {
        Future<void> connect() async {
          await controller.connect();
          if (controller.connected && context.mounted) {
            connected = true;
            Navigator.pop(context);
          } else {
            setState(() {});
          }
        }

        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) => Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sheetHeader(context, 'Google Classroom'),
                const Center(child: StoryArt('screen-06-0', height: 170)),
                Text(
                  'Bring class material home.',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Choose courses, then Studli downloads PDFs and images into subjects. It never uploads, changes, or submits anything.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Optional · One Google account · Files stay on this device',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                TextButton(
                  onPressed: () => setState(() => accountHelp = !accountHelp),
                  child: Text(
                    accountHelp
                        ? 'Hide school account help'
                        : 'Using a school account?',
                  ),
                ),
                if (accountHelp) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'If your school manages your Google account, Android keeps it in a work profile. Open Studli there and connect from that profile — the account does not appear in this profile.',
                  ),
                ],
                if (controller.error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    readableError(controller.error!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: PressScale(
                    child: FilledButton(
                      onPressed: controller.busy ? null : connect,
                      child: Text(
                        controller.busy
                            ? 'Connecting…'
                            : 'Connect Google Classroom',
                      ),
                    ),
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: controller.busy
                        ? null
                        : () => Navigator.pop(context),
                    child: const Text('Not now'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  controller.dispose();
  return connected;
}

class ClassroomSyncPage extends StatefulWidget {
  final LibraryStore store;
  const ClassroomSyncPage({super.key, required this.store});

  @override
  State<ClassroomSyncPage> createState() => _ClassroomSyncPageState();
}

class _ClassroomSyncPageState extends State<ClassroomSyncPage> {
  late final controller = ClassroomSyncController(widget.store);

  @override
  void initState() {
    super.initState();
    controller.load();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Google Classroom'),
      actions: [
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) => controller.connected
              ? SketchButton(
                  Sketch.more,
                  label: 'Classroom options',
                  onPressed: options,
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
    body: AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (!controller.connected) return _notConnected();
        if (controller.phase == ClassroomSyncPhase.noCourses) {
          return const EmptyState(
            art: StoryArt('screen-03-0', height: 220),
            title: 'No active courses found.',
            body:
                'Studli only shows active courses where this Google account is enrolled as a student.',
          );
        }
        return _courseList();
      },
    ),
  );

  Widget _notConnected() => EmptyState(
    art: const StoryArt('screen-06-0', height: 220),
    title: controller.phase == ClassroomSyncPhase.needsReconnect
        ? 'Google needs you again.'
        : 'Classroom stays optional.',
    body: controller.phase == ClassroomSyncPhase.needsReconnect
        ? 'Your downloaded files are safe. Reconnect to resume one-way downloads.'
        : 'Connect only when you want Studli to fetch course files. Nothing is uploaded.',
    action: FilledButton(
      onPressed: controller.busy ? null : controller.connect,
      child: Text(controller.busy ? 'Connecting…' : 'Connect Google Classroom'),
    ),
  );

  Widget _courseList() => RefreshIndicator(
    onRefresh: controller.syncAll,
    child: ListView(
      padding: EdgeInsets.only(
        bottom: 32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
          child: _StatusCard(controller: controller),
        ),
        const SectionLabel('Courses'),
        for (final linked in controller.courses) _courseTile(linked),
        if (controller.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: Text(
              readableError(controller.error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
          child: OutlinedButton.icon(
            onPressed: controller.busy ? null : controller.syncAll,
            icon: const SketchIcon(Sketch.refresh, size: 20),
            label: const Text('Sync all now'),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ClassroomSyncDetailsPage(store: widget.store),
            ),
          ),
          child: const Text('Sync details'),
        ),
      ],
    ),
  );

  Widget _courseTile(LinkedClassroomCourse linked) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      linked.course.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (linked.course.section.isNotEmpty)
                      Text(
                        linked.course.section,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    if (linked.enabled) ...[
                      const SizedBox(height: 8),
                      _SubjectMappingButton(
                        store: widget.store,
                        linked: linked,
                        onSelected: (id) => controller.mapSubject(linked, id),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: controller.busy
                                ? null
                                : () => sync(linked),
                            child: Text(
                              linked.firstSyncConfirmed
                                  ? 'Sync now'
                                  : 'Preview download',
                            ),
                          ),
                          TextButton(
                            onPressed: () => reset(linked),
                            child: const Text('Reset memory'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Switch(
                value: linked.enabled,
                onChanged: controller.busy
                    ? null
                    : (value) => controller.setEnabled(linked, value),
              ),
            ],
          ),
        ),
        const Divider(),
      ],
    ),
  );

  Future<void> sync(LinkedClassroomCourse linked) async {
    if (linked.firstSyncConfirmed) {
      await controller.sync(linked);
      return;
    }
    final plan = await controller.preview(linked);
    if (!mounted || plan == null) return;
    final confirmed = await studliDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Download from ${linked.course.name}?'),
        content: Text(
          '${countLabel(plan.fileCount, 'new file')} · ${formatBytes(plan.knownBytes)}${plan.unknownSizeCount > 0 ? ' plus ${countLabel(plan.unknownSizeCount, 'file')} with size shown by Google only during download' : ''}.\n\n${countLabel(plan.unsupported.length, 'unsupported file')} will be listed in Sync details.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.sync(linked, confirmFirstSync: true);
    }
  }

  Future<void> reset(LinkedClassroomCourse linked) async {
    final confirmed = await studliDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset sync memory?'),
        content: const Text(
          'Downloaded files stay in Studli. This clears file tombstones and first-sync history for this course.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) await controller.resetMemory(linked.course.id);
  }

  Future<void> options() async {
    final action = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Classroom options'),
          ListTile(
            leading: const SketchIcon(Sketch.refresh),
            title: const Text('Sync all now'),
            onTap: () => Navigator.pop(context, 'sync'),
          ),
          ListTile(
            leading: const SketchIcon(Sketch.close),
            title: const Text('Disconnect Google'),
            subtitle: const Text('Keep every downloaded file'),
            onTap: () => Navigator.pop(context, 'disconnect'),
          ),
        ],
      ),
    );
    if (action == 'sync') await controller.syncAll();
    if (action == 'disconnect' && mounted) {
      final confirmed = await studliDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Disconnect Google Classroom?'),
          content: const Text(
            'Course links and sync memory are cleared. Downloaded files stay in your subjects.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Disconnect'),
            ),
          ],
        ),
      );
      if (confirmed == true) await controller.disconnect();
    }
  }
}

class _StatusCard extends StatelessWidget {
  final ClassroomSyncController controller;
  const _StatusCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final (title, body) = switch (controller.phase) {
      ClassroomSyncPhase.connecting => (
        'Connecting',
        'Opening Google securely…',
      ),
      ClassroomSyncPhase.enumerating => (
        'Checking courses',
        'Counting downloadable material…',
      ),
      ClassroomSyncPhase.awaitingConfirmation => (
        'Ready for your review',
        'Confirm each course before its first download.',
      ),
      ClassroomSyncPhase.syncing => (
        'Downloading ${controller.progress.completed} of ${controller.progress.total}',
        controller.progress.currentTitle ??
            'Files are copied into your subjects.',
      ),
      ClassroomSyncPhase.waitingForWifi => (
        'Waiting for Wi-Fi',
        'Background sync only runs on an unmetered network.',
      ),
      ClassroomSyncPhase.needsReconnect => (
        'Reconnect needed',
        'Downloaded files are safe on this device.',
      ),
      ClassroomSyncPhase.partialFailure => (
        'Some files need attention',
        'Open Sync details to retry or review skipped files.',
      ),
      ClassroomSyncPhase.storageLow => (
        'Storage is low',
        'Free some space, then sync again.',
      ),
      _ => (
        'Up to date',
        'One-way download · Wi-Fi background sync every 6 hours',
      ),
    };
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const SketchIcon(Sketch.refresh),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (controller.busy)
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }
}

class _SubjectMappingButton extends StatelessWidget {
  final LibraryStore store;
  final LinkedClassroomCourse linked;
  final ValueChanged<String> onSelected;
  const _SubjectMappingButton({
    required this.store,
    required this.linked,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Subject>>(
    future: store.subjects(),
    builder: (context, snapshot) {
      final subjects = snapshot.data ?? const [];
      final current = subjects.where(
        (subject) => subject.id == linked.subjectId,
      );
      return PressScale(
        child: OutlinedButton(
          onPressed: subjects.isEmpty
              ? null
              : () async {
                  final selected = await sheet<String>(
                    context,
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        sheetHeader(context, 'Save into subject'),
                        for (final subject in subjects)
                          ListTile(
                            title: Text(
                              subject.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: subject.id == linked.subjectId
                                ? const SketchIcon(Sketch.check)
                                : null,
                            onTap: () => Navigator.pop(context, subject.id),
                          ),
                      ],
                    ),
                  );
                  if (selected != null) onSelected(selected);
                },
          child: Text(
            current.isEmpty
                ? 'Choose subject'
                : 'Saves to ${current.first.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    },
  );
}

class ClassroomSyncDetailsPage extends StatelessWidget {
  final LibraryStore store;
  const ClassroomSyncDetailsPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final repository = ClassroomSyncRepository(store);
    return Scaffold(
      appBar: AppBar(title: const Text('Sync details')),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: repository.details(),
        builder: (context, snapshot) {
          final rows = snapshot.data ?? const [];
          final visible = rows
              .where(
                (row) => [
                  'failed',
                  'unsupported',
                  'unavailable',
                ].contains(row['status']),
              )
              .toList();
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (visible.isEmpty) {
            return const EmptyState(
              art: StoryArt('screen-06b-0', height: 210),
              title: 'Nothing needs attention.',
              body:
                  'Skipped and failed Classroom files will appear here with their names.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            itemCount: visible.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (context, index) {
              final row = visible[index];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SketchIcon(
                  row['status'] == 'failed' ? Sketch.refresh : Sketch.info,
                ),
                title: Text(
                  row['title'] as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${row['status']} · ${row['error'] ?? 'No details'}',
                ),
              );
            },
          );
        },
      ),
    );
  }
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
  bool syncing = false;

  Future<LinkedClassroomCourse?> linkedCourse() async {
    final courses = await ClassroomSyncRepository(widget.store).courses();
    final matches = courses.where(
      (course) => course.enabled && course.subjectId == widget.subject.id,
    );
    return matches.isEmpty ? null : matches.first;
  }

  Future<void> sync(LinkedClassroomCourse linked) async {
    if (!linked.firstSyncConfirmed) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ClassroomSyncPage(store: widget.store),
        ),
      );
      return;
    }
    setState(() => syncing = true);
    final controller = ClassroomSyncController(widget.store);
    await controller.load();
    await controller.sync(linked);
    if (mounted && controller.error != null) {
      feedback(context, readableError(controller.error!));
    }
    controller.dispose();
    if (mounted) setState(() => syncing = false);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LinkedClassroomCourse?>(
    future: linkedCourse(),
    builder: (context, snapshot) {
      final linked = snapshot.data;
      if (linked == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
        child: PressScale(
          child: OutlinedButton.icon(
            onPressed: syncing ? null : () => sync(linked),
            icon: syncing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const SketchIcon(Sketch.refresh, size: 20),
            label: Text(syncing ? 'Syncing Classroom…' : 'Sync Classroom now'),
          ),
        ),
      );
    },
  );
}

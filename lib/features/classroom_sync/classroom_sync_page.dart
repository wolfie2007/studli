import 'package:flutter/material.dart' hide DataRow;

import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../ui/design.dart';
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
  bool _archivedExpanded = false;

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
          return EmptyState.notYet(
            art: const StoryArt('screen-03-0', height: 200),
            title: 'No active courses found.',
            body:
                'Studli only shows courses where this Google account is enrolled as a student.',
            action: PressScale(
              child: OutlinedButton.icon(
                onPressed: controller.busy ? null : controller.connect,
                icon: const SketchIcon(Sketch.refresh, size: 18),
                label: const Text('Refresh courses'),
              ),
            ),
          );
        }
        return _courseList();
      },
    ),
  );

  Widget _notConnected() => EmptyState.notYet(
    art: const StoryArt('studli-classroom-onboarding', height: 220),
    title: controller.phase == ClassroomSyncPhase.needsReconnect
        ? 'Google needs you again.'
        : 'Classroom stays optional.',
    body: controller.phase == ClassroomSyncPhase.needsReconnect
        ? 'Your downloaded materials are safe. Reconnect to resume one-way downloads.'
        : 'Connect only when you want Studli to fetch course files. Nothing is uploaded.',
    action: PressScale(
      child: FilledButton(
        onPressed: controller.busy ? null : controller.connect,
        child: Text(controller.busy ? 'Connecting…' : 'Connect Google Classroom'),
      ),
    ),
  );

  Widget _courseList() {
    final active = controller.activeCourses;
    final archived = controller.archivedCourses;

    return RefreshIndicator(
      onRefresh: controller.syncAll,
      child: ListView(
        padding: EdgeInsets.only(
          bottom: 40 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: _StatusCard(controller: controller),
          ),
          const SizedBox(height: 6),
          SectionLabel(archived.isNotEmpty ? 'Active Courses (${active.length})' : 'Courses'),
          if (active.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Text(
                'No active courses right now.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            )
          else
            for (final linked in active)
              _ClassroomCourseCard(
                key: ValueKey(linked.course.id),
                store: widget.store,
                controller: controller,
                linked: linked,
              ),
          if (archived.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _archivedExpanded = !_archivedExpanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(
                    children: [
                      Text(
                        'Archived courses (${archived.length})',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedRotation(
                        turns: _archivedExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_archivedExpanded)
              for (final linked in archived)
                _ClassroomCourseCard(
                  key: ValueKey(linked.course.id),
                  store: widget.store,
                  controller: controller,
                  linked: linked,
                  isArchived: true,
                ),
          ],
          if (controller.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
              child: Text(
                readableError(controller.error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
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
            subtitle: const Text('Keep every downloaded material'),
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
            'Course links and sync memory are cleared. Downloaded materials stay in your subjects.',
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

class _ClassroomCourseCard extends StatefulWidget {
  final LibraryStore store;
  final ClassroomSyncController controller;
  final LinkedClassroomCourse linked;
  final bool isArchived;
  const _ClassroomCourseCard({
    super.key,
    required this.store,
    required this.controller,
    required this.linked,
    this.isArchived = false,
  });

  @override
  State<_ClassroomCourseCard> createState() => _ClassroomCourseCardState();
}

class _ClassroomCourseCardState extends State<_ClassroomCourseCard>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  late final AnimationController _expandCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  late final Animation<double> _expandCurve = CurvedAnimation(
    parent: _expandCtrl,
    curve: Curves.easeOutCubic,
  );

  @override
  void dispose() {
    _expandCtrl.dispose();
    super.dispose();
  }

  void _toggleExpand() {
    setState(() {
      _expanded = !_expanded;
      if (_expanded) {
        _expandCtrl.forward();
      } else {
        _expandCtrl.reverse();
      }
    });
  }

  String get _instructorLabel {
    final t = widget.linked.course.teacherName.trim();
    final s = widget.linked.course.section.trim();
    if (t.isNotEmpty && s.isNotEmpty) return '$t · $s';
    if (t.isNotEmpty) return t;
    if (s.isNotEmpty) return s;
    return 'Instructor unavailable';
  }

  Future<void> _reset(BuildContext context) async {
    final confirmed = await studliDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset sync memory?'),
        content: const Text(
          'Downloaded materials stay in Studli. This clears file tombstones and first-sync history for this course.',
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
    if (confirmed == true) {
      await widget.controller.resetMemory(widget.linked.course.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      color: scheme.surface,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Compact Header Row: Course Title, Instructor Name, Switch, and Chevron
            InkWell(
              onTap: _toggleExpand,
              borderRadius: BorderRadius.circular(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.linked.course.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _instructorLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w400,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: widget.linked.enabled,
                    onChanged: widget.controller.busy
                        ? null
                        : (value) => widget.controller.setEnabled(widget.linked, value),
                  ),
                  const SizedBox(width: 2),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: RotationTransition(
                      turns: Tween(begin: 0.0, end: 0.5).animate(_expandCurve),
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                      ),
                    ),
                    onPressed: _toggleExpand,
                    tooltip: _expanded ? 'Hide details' : 'Show details',
                  ),
                ],
              ),
            ),
            // Expandable Details Section
            SizeTransition(
              sizeFactor: _expandCurve,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    _SubjectMappingButton(
                      store: widget.store,
                      linked: widget.linked,
                      onSelected: (id) =>
                          widget.controller.mapSubject(widget.linked, id),
                    ),
                    const SizedBox(height: 12),
                    if (widget.linked.enabled) ...[
                      _buildActionRow(context),
                    ] else ...[
                      Text(
                        'Turn on the switch above to enable material downloads for this course.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow(BuildContext context) {
    final isSyncing = widget.controller.phase == ClassroomSyncPhase.syncing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isSyncing) ...[
          LinearProgressIndicator(
            value: widget.controller.progress.total > 0
                ? widget.controller.progress.completed / widget.controller.progress.total
                : null,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 8),
          Text(
            'Downloading ${widget.controller.progress.completed} of ${widget.controller.progress.total}${widget.controller.progress.currentTitle != null ? ' · ${widget.controller.progress.currentTitle}' : ''}',
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: PressScale(
                  child: widget.linked.firstSyncConfirmed
                      ? OutlinedButton.icon(
                          onPressed: widget.controller.busy
                              ? null
                              : () => widget.controller.sync(widget.linked),
                          icon: const SketchIcon(Sketch.refresh, size: 18),
                          label: const Text('Sync now'),
                        )
                      : FilledButton.icon(
                          onPressed: widget.controller.busy
                              ? null
                              : () => widget.controller.sync(widget.linked, confirmFirstSync: true),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Download materials'),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _reset(context),
                child: const Text('Reset memory'),
              ),
            ],
          ),
        ],
        if (widget.linked.error != null) ...[
          const SizedBox(height: 8),
          Text(
            widget.linked.error!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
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
        'Downloaded materials are safe on this device.',
      ),
      ClassroomSyncPhase.partialFailure => (
        'Some materials need attention',
        'Open Sync details to retry or review skipped materials.',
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

    final enabledCount = controller.courses.where((c) => c.enabled).length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: controller.phase == ClassroomSyncPhase.needsReconnect ||
                          controller.phase == ClassroomSyncPhase.partialFailure
                      ? Theme.of(context).colorScheme.errorContainer
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: controller.busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : SketchIcon(
                          controller.phase == ClassroomSyncPhase.needsReconnect
                              ? Sketch.info
                              : Sketch.refresh,
                          size: 18,
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: PressScale(
                  child: OutlinedButton.icon(
                    onPressed: controller.busy ? null : controller.syncAll,
                    icon: const SketchIcon(Sketch.refresh, size: 16),
                    label: Text(enabledCount > 0 ? 'Sync active ($enabledCount)' : 'Sync all'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ClassroomSyncDetailsPage(store: controller.store),
                  ),
                ),
                child: const Text('Sync details'),
              ),
            ],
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
            return const EmptyState.notYet(
              art: StoryArt('screen-06b-0', height: 210),
              title: 'Nothing needs attention.',
              body:
                  'Skipped and failed Classroom materials will appear here with their names.',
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

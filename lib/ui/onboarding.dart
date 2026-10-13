import 'package:flutter/material.dart';
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/indexer.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'subject_forms.dart';
import 'import_page.dart';
import 'illustration_motion.dart';
import '../features/classroom_sync/classroom_sync_page.dart';

class OnboardingPage extends StatefulWidget {
  final LibraryStore store;
  final VoidCallback onRestore;
  final int sharedCount;
  final LibraryIndexer? indexer;
  const OnboardingPage({
    super.key,
    required this.store,
    required this.onRestore,
    this.sharedCount = 0,
    this.indexer,
  });
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with SingleTickerProviderStateMixin {
  late final pager = AnimationController.unbounded(vsync: this, value: 0);
  int step = 0;
  bool busy = false;
  String? error;
  final name = TextEditingController();
  final chosen = <String>{};
  List<IncomingFile> files = [];
  static const scenes = [
    (
      'Save anything.\nKeep it together.',
      'PDFs, screenshots and notes, collected into your own subjects.',
      'screen-02-0',
    ),
    (
      'Your subjects.\nYour little shelf.',
      'Give each course a home. Find the material where you expect it.',
      'screen-03-0',
    ),
    (
      'Find the line.\nEven with a typo.',
      'Search inside your files, see the matching words and open the exact PDF page.',
      'screen-04-0',
    ),
    (
      'Your library.\nOn your phone.',
      'Read and search offline. Your library stays local. Back up to a file when you choose.',
      'screen-05-0',
    ),
  ];
  @override
  void dispose() {
    pager.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> next() async {
    if (step < 3) {
      final target = step + 1;
      setState(() => step = target);
      Motion.haptic(context);
      if (Motion.reduced(context)) {
        pager.animateTo(
          target.toDouble(),
          duration: Motion.fast,
          curve: Motion.easeOut,
        );
      } else {
        pager.animateWith(
          Motion.simulation(
            pager.value,
            target.toDouble(),
            pager.velocity,
            Motion.pagerSpring,
          ),
        );
      }
      return;
    }
    if (step < 7) {
      setState(() => step++);
      return;
    }
    setState(() => busy = true);
    try {
      for (final subject in chosen) {
        final existing = await widget.store.subjects();
        if (!existing.any((s) => normalize(s.name) == normalize(subject))) {
          await widget.store.saveSubject(subject);
        }
      }
      await widget.store.saveProfile({
        'name': name.text.trim(),
        'complete': true,
      });
      if (files.isNotEmpty && mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ImportPage(
              store: widget.store,
              files: files,
              onSaved: widget.store.changed,
              indexer: widget.indexer,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pick() async {
    try {
      files = await PlatformBridge.pick();
      if (mounted) setState(() => step = 5);
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    }
  }

  Future<void> reminders() async {
    try {
      await PlatformBridge.notificationPermission(request: true);
      await widget.store.setSetting('reminder', 'monthly');
      await PlatformBridge.reminder('monthly');
    } catch (e) {
      if (mounted) feedback(context, readableError(e));
    }
    if (mounted) setState(() => step = 6);
  }

  Future<void> classroom() async {
    await showClassroomConnectSheet(context, widget.store);
    if (mounted) setState(() => step = 7);
  }

  @override
  Widget build(BuildContext context) => FadeThrough(
    identity: step < 4 ? 'intro' : step,
    child: step < 4
        ? intro(context)
        : Scaffold(
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: LayoutBuilder(
                    builder: (context, c) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (step < 4) ...[
                                Row(
                                  children: [
                                    for (var i = 0; i < 4; i++)
                                      Expanded(
                                        child: Container(
                                          height: 3,
                                          margin: const EdgeInsets.only(
                                            right: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: i <= step
                                                ? accent
                                                : Theme.of(
                                                    context,
                                                  ).colorScheme.outline,
                                            borderRadius: BorderRadius.circular(
                                              3,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: PressScale(
                                    child: TextButton(
                                      onPressed: () => setState(() => step = 4),
                                      child: const Text('Skip'),
                                    ),
                                  ),
                                ),
                                Center(
                                  child: StoryArt(
                                    scenes[step].$3,
                                    height: (c.maxHeight * .39).clamp(170, 304),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                Text(
                                  scenes[step].$1,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineLarge,
                                ),
                                const SizedBox(height: 19),
                                Text(
                                  scenes[step].$2,
                                  style: Theme.of(context).textTheme.bodyLarge
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 36),
                                SizedBox(
                                  width: double.infinity,
                                  child: PressScale(
                                    child: FilledButton(
                                      onPressed: next,
                                      child: Text(
                                        step == 3 ? 'Get started' : 'Next',
                                      ),
                                    ),
                                  ),
                                ),
                              ] else if (step == 4 || step == 5) ...[
                                Text(
                                  step == 4
                                      ? 'Just the files\nyou choose.'
                                      : 'A little nudge.\nOnly if you want.',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineLarge,
                                ),
                                Center(
                                  child: StoryArt(
                                    step == 4 ? 'screen-06-0' : 'screen-07-0',
                                    height: 280,
                                  ),
                                ),
                                Text(
                                  step == 4
                                      ? 'Choose PDFs in Files or screenshots in Photos. Studli imports a copy of the items you select. You can do this later from your library.'
                                      : 'An occasional reminder to keep a local backup. No streaks, study pressure or daily nudges.',
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                                const SizedBox(height: 28),
                                SizedBox(
                                  width: double.infinity,
                                  child: PressScale(
                                    child: FilledButton(
                                      onPressed: step == 4 ? pick : reminders,
                                      child: Text(
                                        step == 4
                                            ? 'Choose files'
                                            : 'Enable backup reminders',
                                      ),
                                    ),
                                  ),
                                ),
                                Center(
                                  child: PressScale(
                                    child: TextButton(
                                      onPressed: next,
                                      child: const Text('Not now'),
                                    ),
                                  ),
                                ),
                              ] else if (step == 6) ...[
                                Text(
                                  'Class files.\nAlready sorted.',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineLarge,
                                ),
                                const Center(
                                  child: StoryArt('screen-06b-0', height: 280),
                                ),
                                Text(
                                  'Optionally connect Google Classroom for one-way downloads. You choose the courses and subjects; Studli never uploads or submits anything.',
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                                const SizedBox(height: 28),
                                SizedBox(
                                  width: double.infinity,
                                  child: PressScale(
                                    child: FilledButton(
                                      onPressed: classroom,
                                      child: const Text(
                                        'Connect Google Classroom',
                                      ),
                                    ),
                                  ),
                                ),
                                Center(
                                  child: PressScale(
                                    child: TextButton(
                                      onPressed: next,
                                      child: const Text('Not now'),
                                    ),
                                  ),
                                ),
                              ] else ...[
                                Text(
                                  'Make room for\nyour subjects.',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineLarge,
                                ),
                                const SizedBox(height: 15),
                                const Text(
                                  'Start with the courses you use most.',
                                ),
                                const SizedBox(height: 28),
                                TextField(
                                  controller: name,
                                  maxLength: 60,
                                  decoration: const InputDecoration(
                                    labelText: 'Your name (optional)',
                                  ),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'Starter subjects',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 9,
                                  runSpacing: 9,
                                  children: [
                                    for (final s in [
                                      'Data Structures',
                                      'Operating Systems',
                                      'Calculus',
                                      'Physics',
                                      'English',
                                      'Digital Logic',
                                    ])
                                      PressScale(
                                        child: FilterChip(
                                          label: Text(s),
                                          selected: chosen.contains(s),
                                          onSelected: (v) => setState(
                                            () => v
                                                ? chosen.add(s)
                                                : chosen.remove(s),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                PressScale(
                                  child: TextButton.icon(
                                    onPressed: () async {
                                      await editSubject(context, widget.store);
                                      if (mounted) setState(() {});
                                    },
                                    icon: const SketchIcon(
                                      Sketch.add,
                                      size: 20,
                                    ),
                                    label: const Text('Add your own subject'),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                const Text('Your library stays on this phone.'),
                                const SizedBox(height: 24),
                                SizedBox(
                                  width: double.infinity,
                                  child: PressScale(
                                    child: FilledButton(
                                      onPressed: busy ? null : next,
                                      child: Text(
                                        busy
                                            ? 'Creating your shelf…'
                                            : chosen.isEmpty
                                            ? 'Open my library'
                                            : 'Create ${countLabel(chosen.length, 'subject')}',
                                      ),
                                    ),
                                  ),
                                ),
                                Center(
                                  child: PressScale(
                                    child: TextButton(
                                      onPressed: busy
                                          ? null
                                          : () {
                                              chosen.clear();
                                              next();
                                            },
                                      child: const Text('Set up later'),
                                    ),
                                  ),
                                ),
                                Center(
                                  child: PressScale(
                                    child: TextButton(
                                      onPressed: widget.onRestore,
                                      child: const Text(
                                        'Restore a saved library',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              if (error != null) Text(error!),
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

  Widget intro(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: LayoutBuilder(
            builder: (context, c) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 17, 24, 0),
                  child: AnimatedBuilder(
                    animation: pager,
                    builder: (context, _) => Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 4; i++)
                          Container(
                            width:
                                9 +
                                23 * (1 - (pager.value - i).abs()).clamp(0, 1),
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: Color.lerp(
                                Theme.of(context).colorScheme.outline,
                                accent,
                                (1 - (pager.value - i).abs()).clamp(0, 1),
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 24),
                    child: PressScale(
                      child: TextButton(
                        onPressed: () => setState(() => step = 4),
                        child: const Text('Skip'),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: MotionPager(
                    progress: pager,
                    selected: step,
                    onSelected: (i) {
                      if (i != step) Motion.haptic(context);
                      setState(() => step = i);
                    },
                    children: [
                      for (var i = 0; i < 4; i++)
                        SingleChildScrollView(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedBuilder(
                                  animation: pager,
                                  child: DrawnStoryArt(
                                    scenes[i].$3,
                                    height: (c.maxHeight * .39).clamp(170, 304),
                                    active: step == i,
                                  ),
                                  builder: (context, child) =>
                                      Transform.translate(
                                        offset: Offset(
                                          Motion.reduced(context)
                                              ? 0
                                              : (i - pager.value) * 18,
                                          0,
                                        ),
                                        child: child,
                                      ),
                                ),
                                const SizedBox(height: 24),
                                for (final line
                                    in scenes[i].$1.split('\n').indexed)
                                  StaggerIn(
                                    index: line.$1,
                                    child: Text(
                                      line.$2,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.headlineLarge,
                                    ),
                                  ),
                                const SizedBox(height: 19),
                                Text(
                                  scenes[i].$2,
                                  style: Theme.of(context).textTheme.bodyLarge
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 36),
                                SizedBox(
                                  width: double.infinity,
                                  child: PressScale(
                                    child: FilledButton(
                                      onPressed: next,
                                      child: Text(
                                        i == 3 ? 'Get started' : 'Next',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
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

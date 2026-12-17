import 'package:flutter/material.dart';
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/indexer.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'subject_forms.dart';
import 'import_page.dart';
import 'widgets_page.dart';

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

class _OnboardingPageState extends State<OnboardingPage> {
  int step = 0;
  bool busy = false;
  String? error;
  final name = TextEditingController();
  final chosen = <String>{};
  List<IncomingFile> files = [];

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> next() async {
    if (busy) return;
    if (step < 2) {
      setState(() => step++);
      return;
    }
    setState(() => busy = true);
    try {
      await widget.store.saveProfile({
        'name': name.text.trim(),
        'complete': true,
      }, starterSubjects: List.unmodifiable(chosen));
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

  Future<void> skip() async {
    if (step < 2) {
      setState(() => step = 2);
      return;
    }
    if (busy) return;
    chosen.clear();
    await next();
  }

  Future<void> pick() async {
    try {
      final picked = await PlatformBridge.pick();
      if (mounted && picked.isNotEmpty) {
        setState(() {
          files = picked;
          step = 2;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    }
  }

  @override
  Widget build(BuildContext context) => FadeThrough(
    identity: step,
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
              child: Column(
                children: [
                  _header(context),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: c.maxHeight),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (step == 0) _welcome(context),
                              if (step == 1) _chooseFiles(context),
                              if (step == 2) _subjects(context),
                              if (error != null) ...[
                                const SizedBox(height: 12),
                                Text(error!),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) => Row(
    children: [
      Expanded(child: _progress(context)),
      const SizedBox(width: 8),
      PressScale(
        child: TextButton(
          onPressed: step == 2 && busy ? null : skip,
          child: const Text('Skip'),
        ),
      ),
    ],
  );

  Widget _progress(BuildContext context) => Row(
    children: [
      for (var i = 0; i < 3; i++)
        Expanded(
          child: Container(
            height: 3,
            margin: const EdgeInsets.only(right: 5),
            decoration: BoxDecoration(
              color: i <= step ? accent : Theme.of(context).colorScheme.outline,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
    ],
  );

  Widget _welcome(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Center(
        child: StoryArt(
          'screen-02-0',
          height: (MediaQuery.sizeOf(context).height * .31).clamp(170, 280),
        ),
      ),
      const SizedBox(height: 24),
      Text('Save anything.', style: Theme.of(context).textTheme.headlineLarge),
      const SizedBox(height: 19),
      Text(
        'PDFs, screenshots and notes, kept in one place.',
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 36),
      SizedBox(
        width: double.infinity,
        child: PressScale(
          child: FilledButton(onPressed: next, child: const Text('Next')),
        ),
      ),
    ],
  );

  Widget _chooseFiles(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Center(
        child: StoryArt(
          'screen-06-0',
          height: (MediaQuery.sizeOf(context).height * .31).clamp(170, 280),
        ),
      ),
      const SizedBox(height: 24),
      Text('Choose files.', style: Theme.of(context).textTheme.headlineLarge),
      const SizedBox(height: 19),
      Text(
        'Studli imports a copy; originals stay where they are.',
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 36),
      SizedBox(
        width: double.infinity,
        child: PressScale(
          child: FilledButton(
            onPressed: pick,
            child: const Text('Choose files'),
          ),
        ),
      ),
    ],
  );

  Widget _subjects(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Make room for your subjects.',
        style: Theme.of(context).textTheme.headlineLarge,
      ),
      const SizedBox(height: 28),
      TextField(
        controller: name,
        enabled: !busy,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'Your name'),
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
                onSelected: busy
                    ? null
                    : (v) =>
                          setState(() => v ? chosen.add(s) : chosen.remove(s)),
              ),
            ),
        ],
      ),
      PressScale(
        child: TextButton.icon(
          onPressed: busy
              ? null
              : () async {
                  await editSubject(context, widget.store);
                  if (mounted) setState(() {});
                },
          icon: const SketchIcon(Sketch.add, size: 20),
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
        child: Column(
          children: [
            PressScale(
              child: TextButton(
                onPressed: busy ? null : widget.onRestore,
                child: const Text('Restore a saved library'),
              ),
            ),
            PressScale(
              child: TextButton(
                onPressed: busy
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const WidgetsPage()),
                      ),
                child: const Text('See widgets'),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

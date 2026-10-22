import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../services/widget_sync.dart';
import '../../ui/design.dart';
import 'exam_models.dart';
import 'exam_repository.dart';

Future<void> showExamSheet(
  BuildContext context, {
  required LibraryStore store,
  String? examId,
}) async {
  final repo = ExamRepository(store);
  final existing = examId != null ? await repo.examById(examId) : null;
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) =>
        _ExamSheetContent(store: store, repo: repo, existing: existing),
  );
}

class _ExamSheetContent extends StatefulWidget {
  final LibraryStore store;
  final ExamRepository repo;
  final Exam? existing;
  const _ExamSheetContent({
    required this.store,
    required this.repo,
    this.existing,
  });

  @override
  State<_ExamSheetContent> createState() => _ExamSheetContentState();
}

class _ExamSheetContentState extends State<_ExamSheetContent> {
  late final TextEditingController _subjectController;
  late final TextEditingController _roomController;
  late DateTime _selectedDate;
  TimeOfDay? _selectedTime;
  String? _selectedSubjectId;
  List<Subject> _subjects = [];
  late final String _draftId = widget.existing?.id ?? const Uuid().v4();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _subjectController = TextEditingController(text: ex?.subject ?? '');
    _roomController = TextEditingController(text: ex?.room ?? '');
    _selectedSubjectId = ex?.subjectId;
    if (ex != null && ex.date.isNotEmpty) {
      _selectedDate =
          DateTime.tryParse(ex.date) ??
          DateTime.now().add(const Duration(days: 7));
    } else {
      _selectedDate = DateTime.now().add(const Duration(days: 7));
    }
    if (ex?.time != null && ex!.time!.contains(':')) {
      final parts = ex.time!.split(':');
      _selectedTime = TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 10,
        minute: int.tryParse(parts[1]) ?? 0,
      );
    }
    _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    final list = await widget.store.subjects();
    if (mounted) setState(() => _subjects = list);
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _roomController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _subjectController.text.trim();
    if (title.isEmpty) return;
    final dateStr = _selectedDate.toIso8601String().substring(0, 10);
    final timeStr = _selectedTime != null
        ? '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}'
        : null;

    final exam = Exam(
      id: _draftId,
      subjectId: _selectedSubjectId,
      subject: title,
      date: dateStr,
      time: timeStr,
      room: _roomController.text.trim().isNotEmpty
          ? _roomController.text.trim()
          : null,
    );

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.saveExam(exam);
      WidgetSync.request();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = readableError(error);
        });
      }
    }
  }

  Future<void> _delete() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (widget.existing != null) {
        await widget.repo.deleteExam(widget.existing!.id);
        WidgetSync.request();
      }
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = readableError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final padBottom = MediaQuery.viewInsetsOf(context).bottom;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color:
            Theme.of(context).bottomSheetTheme.backgroundColor ??
            scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + padBottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.existing != null ? 'Edit exam' : 'Add exam date',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: scheme.onSurface,
                ),
              ),
              if (widget.existing != null)
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: accent),
                  onPressed: _saving ? null : _delete,
                  tooltip: 'Delete exam',
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_subjects.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              initialValue: _selectedSubjectId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Link to subject (optional)',
                filled: true,
                fillColor: scheme.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text(
                    'None (custom name)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ..._subjects.map(
                  (s) => DropdownMenuItem(
                    value: s.id,
                    child: Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (id) {
                setState(() {
                  _selectedSubjectId = id;
                  if (id != null) {
                    final sub = _subjects.firstWhere((s) => s.id == id);
                    _subjectController.text = sub.name;
                  }
                });
              },
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _subjectController,
            decoration: InputDecoration(
              labelText: 'Exam / Subject name',
              filled: true,
              fillColor: scheme.surfaceContainerHighest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(
                    '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(9999),
                    );
                    if (mounted && picked != null) {
                      setState(() => _selectedDate = picked);
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.access_time, size: 18),
                  label: Text(
                    _selectedTime != null
                        ? '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}'
                        : 'No time',
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime:
                          _selectedTime ?? const TimeOfDay(hour: 10, minute: 0),
                    );
                    if (mounted && picked != null) {
                      setState(() => _selectedTime = picked);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _roomController,
            decoration: InputDecoration(
              labelText: 'Room / Hall (optional)',
              filled: true,
              fillColor: scheme.surfaceContainerHighest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: scheme.error)),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: _saving ? null : _save,
            child: Text(widget.existing != null ? 'Save changes' : 'Add exam'),
          ),
        ],
      ),
    );
  }
}

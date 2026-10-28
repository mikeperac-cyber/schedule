import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../rules.dart';
import '../schedule_store.dart';
import 'student_color_ui.dart';

/// Opens the add/edit lesson dialog. [onAddStudent] is called when there are no students yet.
/// [presetStudentId] pre-selects a student (and their default price), e.g. from the students page.
Future<void> showLessonDialog(BuildContext c, ScheduleStore store,
    {Lesson? existing, DateTime? start, String? presetStudentId, VoidCallback? onAddStudent}) {
  return showDialog<void>(
    context: c,
    builder: (_) => _LessonDialog(
        store: store, existing: existing, start: start, presetStudentId: presetStudentId, onAddStudent: onAddStudent),
  );
}

String _hm(DateTime d) => DateFormat.Hm().format(d);

class _LessonDialog extends StatefulWidget {
  final ScheduleStore store;
  final Lesson? existing;
  final DateTime? start;
  final String? presetStudentId;
  final VoidCallback? onAddStudent;
  const _LessonDialog(
      {required this.store, this.existing, this.start, this.presetStudentId, this.onAddStudent});

  @override
  State<_LessonDialog> createState() => _LessonDialogState();
}

class _LessonDialogState extends State<_LessonDialog> {
  late String? _studentId = widget.existing?.studentId ?? widget.presetStudentId;
  late DateTime _date = widget.existing?.start ?? widget.start ?? DateTime.now();
  late TimeOfDay _time = TimeOfDay.fromDateTime(_date);
  late final _duration = TextEditingController(
      text: '${widget.existing == null ? 60 : widget.existing!.end.difference(widget.existing!.start).inMinutes}');
  late final _price = TextEditingController(
      text: widget.existing?.price.toStringAsFixed(2) ??
          (widget.presetStudentId == null
              ? ''
              : (widget.store.studentById(widget.presetStudentId!)?.defaultPrice ?? 0).toStringAsFixed(2)));
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late bool _paid = widget.existing?.paid ?? false;
  bool _repeat = false;
  DateTime? _until;
  String? _error;
  bool _saving = false;

  bool get _isNew => widget.existing == null;

  DateTime get _start => DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  Future<SeriesScope?> _askScope(String verb) => showDialog<SeriesScope>(
        context: context,
        builder: (c) => SimpleDialog(title: Text('$verb recurring lesson'), children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(c, SeriesScope.thisOnly), child: const Text('This lesson')),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, SeriesScope.thisAndFollowing), child: const Text('This and following')),
        ]),
      );

  Future<bool> _confirmClash(List<Lesson> clashes) async {
    final names = clashes
        .map((l) => '${widget.store.studentById(l.studentId)?.name ?? '?'} ${_hm(l.start)}–${_hm(l.end)}')
        .join(', ');
    return await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Clash'),
            content: Text('Clashes with: $names'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save anyway')),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _save() async {
    final minutes = int.tryParse(_duration.text.trim());
    final price = parsePrice(_price.text);
    if (_studentId == null) return setState(() => _error = 'Choose a student');
    if (minutes == null || minutes <= 0) return setState(() => _error = 'Duration must be a positive number of minutes');
    if (price == null) return setState(() => _error = 'Enter a valid price');
    final start = _start;
    final old = widget.existing;
    final lesson = Lesson(
      id: old?.id ?? const Uuid().v4(),
      studentId: _studentId!,
      start: start,
      end: start.add(Duration(minutes: minutes)),
      price: price,
      paid: _paid,
      notes: _notes.text,
      seriesId: old?.seriesId,
    );
    final clashes = findClashes(lesson, widget.store.lessons);
    if (clashes.isNotEmpty && !await _confirmClash(clashes)) return;
    SeriesScope? scope;
    if (old?.seriesId != null) {
      scope = await _askScope('Save');
      if (scope == null) return;
    }
    await _store(() => _isNew
        ? _repeat
            ? widget.store.addWeeklySeries(lesson, until: _until)
            : widget.store.upsertLesson(lesson)
        : scope != null
            ? widget.store.updateLessonInSeries(lesson, scope)
            : widget.store.upsertLesson(lesson));
  }

  /// Runs a store change; closes on success, otherwise shows the error and stays open.
  Future<void> _store(Future<void> Function() change) async {
    if (_saving) return; // a second click before the button greys out
    setState(() => _saving = true);
    try {
      await change();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDelete() async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Delete this lesson?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
          ],
        ),
      ) ??
      false;

  Future<void> _delete() async {
    final l = widget.existing!;
    // The series scope prompt doubles as confirmation.
    final scope = l.seriesId == null ? (await _confirmDelete() ? SeriesScope.thisOnly : null) : await _askScope('Delete');
    if (scope == null) return;
    await _store(() => widget.store.deleteLesson(l, scope));
  }

  Future<void> _pickDate({required bool forUntil}) async {
    final d = await showDatePicker(
      context: context,
      initialDate: forUntil ? (_until ?? _date) : _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => forUntil ? _until = d : _date = d);
  }

  @override
  Widget build(BuildContext context) {
    final students = widget.store.students;
    if (students.isEmpty) {
      return AlertDialog(
        title: const Text('Add a student first'),
        content: const Text('Lessons need a student.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              widget.onAddStudent?.call();
            },
            child: const Text('Go to Students'),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(_isNew ? 'New lesson' : 'Edit lesson'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<String>(
              initialValue: _studentId,
              decoration: const InputDecoration(labelText: 'Student'),
              items: [
                for (final s in students)
                  DropdownMenuItem(
                    value: s.id,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      StudentColorDot(key: ValueKey('lesson-student-dot-${s.id}'), student: s, size: 10),
                      const SizedBox(width: 8),
                      Text(s.name),
                    ]),
                  ),
              ],
              onChanged: (id) => setState(() {
                _studentId = id;
                _price.text = widget.store.studentById(id!)!.defaultPrice.toStringAsFixed(2);
              }),
            ),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton(onPressed: () => _pickDate(forUntil: false), child: Text(DateFormat.yMMMd().format(_date))),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  final t = await showTimePicker(context: context, initialTime: _time);
                  if (t != null) setState(() => _time = t);
                },
                child: Text(_time.format(context)),
              ),
            ]),
            TextField(controller: _duration, decoration: const InputDecoration(labelText: 'Duration (minutes)')),
            // Quick picks for the common lesson lengths.
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in const [30, 45, 60, 90])
                ChoiceChip(
                  label: Text('$m min'),
                  visualDensity: VisualDensity.compact,
                  selected: _duration.text.trim() == '$m',
                  onSelected: (_) => setState(() => _duration.text = '$m'),
                ),
            ]),
            const SizedBox(height: 8),
            TextField(controller: _price, decoration: const InputDecoration(labelText: 'Price', prefixText: '₺ ')),
            TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Notes')),
            CheckboxListTile(
              value: _paid,
              onChanged: (v) => setState(() => _paid = v!),
              title: const Text('Paid'),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            if (_isNew) ...[
              CheckboxListTile(
                value: _repeat,
                onChanged: (v) => setState(() => _repeat = v!),
                title: const Text('Repeat weekly'),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
              if (_repeat)
                Row(children: [
                  OutlinedButton(
                    onPressed: () => _pickDate(forUntil: true),
                    child: Text(_until == null ? 'Repeat until: no end' : 'Until ${DateFormat.yMMMd().format(_until!)}'),
                  ),
                  if (_until != null)
                    IconButton(icon: const Icon(Icons.clear), tooltip: 'No end date', onPressed: () => setState(() => _until = null)),
                ]),
            ],
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
      ),
      actions: [
        if (!_isNew) TextButton(onPressed: _delete, child: const Text('Delete')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../rules.dart';
import '../schedule_store.dart';
import '../student_colors.dart';
import 'lesson_dialog.dart';
import 'student_color_ui.dart';

final _money = NumberFormat.currency(symbol: '₺', decimalDigits: 2);

class StudentsPage extends StatelessWidget {
  final ScheduleStore store;
  const StudentsPage({super.key, required this.store});

  static Future<void> _orSnack(BuildContext context, Future<void> Function() save) async {
    try {
      await save();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  Future<void> _delete(BuildContext context, Student s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${s.name} and their ${store.lessonCountFor(s.id)} lessons?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true && context.mounted) await _orSnack(context, () => store.deleteStudent(s.id));
  }

  Future<void> _markPaid(BuildContext context, Lesson l) => _orSnack(context, () => store.upsertLesson(Lesson(
        id: l.id,
        studentId: l.studentId,
        start: l.start,
        end: l.end,
        price: l.price,
        paid: true,
        notes: l.notes,
        seriesId: l.seriesId,
      )));

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton(
          onPressed: () => _StudentDialog.show(context, store),
          child: const Icon(Icons.add),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final now = store.now();
            if (store.students.isEmpty) return const Center(child: Text('No students yet — click + to add one'));
            return ListView(children: [
              for (final s in store.students)
                _row(
                  context,
                  s,
                  owedBy(s.id, store.lessons, now),
                  [
                    for (final l in store.lessons)
                      if (l.studentId == s.id && !l.paid && !l.start.isAfter(now)) l,
                  ],
                  [
                    for (final l in store.lessons)
                      if (l.studentId == s.id && l.start.isAfter(now)) l,
                  ],
                ),
            ]);
          },
        ),
      );

  Widget _row(BuildContext context, Student s, double owed, List<Lesson> unpaid, List<Lesson> upcoming) => ExpansionTile(
        key: ValueKey(s.id),
        title: Row(children: [
          StudentColorDot(key: ValueKey('student-dot-${s.id}'), student: s),
          const SizedBox(width: 8),
          Flexible(child: Text(s.name)),
        ]),
        subtitle: Text([
          if (s.phone.isNotEmpty) s.phone,
          if (upcoming.isNotEmpty) 'Next: ${DateFormat('d MMM HH:mm').format(upcoming.first.start)}',
        ].join('  ·  ')),
        // Leading arrow, since the custom trailing row replaces the default one.
        controlAffinity: ListTileControlAffinity.leading,
        trailing: Wrap(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          runSpacing: 4,
          children: [
            Text('Owed: ${_money.format(owed)}', style: owed > 0 ? const TextStyle(color: Colors.red) : null),
            IconButton(
              icon: const Icon(Icons.event_available),
              tooltip: 'Schedule lesson',
              onPressed: () => showLessonDialog(context, store, presetStudentId: s.id),
            ),
            IconButton(icon: const Icon(Icons.edit), tooltip: 'Edit', onPressed: () => _StudentDialog.show(context, store, existing: s)),
            IconButton(icon: const Icon(Icons.delete), tooltip: 'Delete', onPressed: () => _delete(context, s)),
          ],
        ),
        children: [
          if (unpaid.isEmpty && upcoming.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('No lessons yet — use the schedule button to add one.')),
          if (unpaid.isNotEmpty)
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Unpaid (past lessons)')),
          for (final l in unpaid)
            CheckboxListTile(
              value: l.paid,
              onChanged: (_) => _markPaid(context, l),
              title: Text('${DateFormat('d MMM y, HH:mm').format(l.start)} · ${_money.format(l.price)}'),
            ),
          if (upcoming.isNotEmpty)
            const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Upcoming lessons')),
          for (final l in upcoming)
            ListTile(
              dense: true,
              title: Text(DateFormat('EEE, d MMM y · HH:mm').format(l.start)),
              subtitle: Text('${_money.format(l.price)} · ${l.paid ? 'Paid' : 'Unpaid'}'),
            ),
        ],
      );
}

class _StudentDialog extends StatefulWidget {
  final ScheduleStore store;
  final Student? existing;
  const _StudentDialog(this.store, this.existing);

  static Future<void> show(BuildContext context, ScheduleStore store, {Student? existing}) =>
      showDialog<void>(context: context, builder: (_) => _StudentDialog(store, existing));

  @override
  State<_StudentDialog> createState() => _StudentDialogState();
}

class _StudentDialogState extends State<_StudentDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _price = TextEditingController(text: (widget.existing?.defaultPrice ?? 0).toStringAsFixed(2));
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late int? _color = widget.existing?.color;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _phone, _price, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_color == null) {
      setState(() => _error = 'Choose a color');
      return;
    }
    try {
      await widget.store.upsertStudent(Student(
        id: widget.existing?.id ?? const Uuid().v4(),
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        notes: _notes.text.trim(),
        defaultPrice: parsePrice(_price.text)!,
        color: _color,
      ));
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save: $e');
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing == null ? 'Add student' : 'Edit student'),
        content: Form(
          key: _form,
          child: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (v) => v == null || v.trim().isEmpty ? 'Name is required' : null,
              ),
              TextFormField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone')),
              TextFormField(
                controller: _price,
                decoration: const InputDecoration(labelText: 'Default price'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) => parsePrice(v ?? '') == null ? 'Enter a valid price' : null,
              ),
              TextFormField(controller: _notes, decoration: const InputDecoration(labelText: 'Notes')),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Color', style: Theme.of(context).textTheme.labelLarge),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 0; i < studentColorPalette.length; i++)
                  Tooltip(
                    message: studentColorNames[i],
                    child: InkWell(
                      key: ValueKey('student-color-${studentColorPalette[i]}'),
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() {
                        _color = studentColorPalette[i];
                        _error = null;
                      }),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(studentColorPalette[i]),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == studentColorPalette[i]
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: _color == studentColorPalette[i]
                            ? const Icon(Icons.check, size: 16, color: Colors.white)
                            : null,
                      ),
                    ),
                  ),
              ]),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';
import 'package:lesson_scheduler/student_colors.dart';
import 'package:lesson_scheduler/ui/lesson_dialog.dart';
import 'package:lesson_scheduler/ui/student_color_ui.dart';

import '../failing_storage.dart';

void main() {
  late Directory dir;
  late ScheduleStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lesson_ui');
    store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')));
    await store.upsertStudent(
        Student(id: 's1', name: 'Ayşe', defaultPrice: 500, color: studentColorPalette[2]));
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> open(WidgetTester t, DateTime? start, {Lesson? existing, String? presetStudentId}) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
            onPressed: () => showLessonDialog(c, store, start: start, existing: existing, presetStudentId: presetStudentId),
            child: const Text('open')),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Future<void> pickAyse(WidgetTester t) async {
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('Ayşe').last);
    await t.pumpAndSettle();
  }

  // Taps a button whose handler writes to disk, giving real IO time to finish.
  Future<void> tapAndWait(WidgetTester t, String label) async {
    await t.runAsync(() async {
      await t.tap(find.text(label));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pumpAndSettle();
  }

  Future<void> seedClash(WidgetTester t) => t.runAsync(() => store.upsertLesson(Lesson(
      id: 'l0', studentId: 's1', start: DateTime(2026, 10, 27, 18), end: DateTime(2026, 10, 27, 19), price: 500)));

  testWidgets('student dropdown shows the student color', (t) async {
    await open(t, DateTime(2026, 10, 27, 18));
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    final dot = t.widget<StudentColorDot>(find.byKey(const ValueKey('lesson-student-dot-s1')).last);
    expect(dot.student?.color, studentColorPalette[2]);
  });

  testWidgets('saving a new lesson adds it', (t) async {
    await open(t, DateTime(2026, 10, 27, 18));
    await pickAyse(t);
    await tapAndWait(t, 'Save');
    expect(store.lessons.length, 1);
    expect(store.lessons.single.price, 500);
  });

  testWidgets('clash prompts and cancel keeps store unchanged', (t) async {
    await seedClash(t);
    await open(t, DateTime(2026, 10, 27, 18, 30));
    await pickAyse(t);
    await tapAndWait(t, 'Save');
    expect(find.text('Save anyway'), findsOneWidget);
    await tapAndWait(t, 'Cancel');
    expect(store.lessons.length, 1);
  });

  testWidgets('save anyway adds clashing lesson', (t) async {
    await seedClash(t);
    await open(t, DateTime(2026, 10, 27, 18, 30));
    await pickAyse(t);
    await tapAndWait(t, 'Save');
    await tapAndWait(t, 'Save anyway');
    expect(store.lessons.length, 2);
  });

  testWidgets('deleting a single lesson asks first; cancel keeps it', (t) async {
    await seedClash(t);
    await open(t, null, existing: store.lessons.single);
    expect(find.text('500.00'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(find.text('Delete this lesson?'), findsOneWidget);
    await tapAndWait(t, 'Cancel');
    expect(store.lessons.length, 1);
    expect(find.text('Edit lesson'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(FilledButton, 'Delete'));
      // The confirm dialog only finishes popping (resuming the handler) as frames are pumped.
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await t.pumpAndSettle();
    expect(store.lessons, isEmpty);
  });

  testWidgets('a failed save shows the error and keeps the dialog open', (t) async {
    final fs = FailingStorage(File('${dir.path}/fail.json'));
    store = ScheduleStore(fs);
    await t.runAsync(() => store.upsertStudent(Student(id: 's1', name: 'Ayşe', defaultPrice: 500)));
    fs.fail = true;
    await open(t, DateTime(2026, 10, 27, 18));
    await pickAyse(t);
    expect(find.text('500.00'), findsOneWidget);
    await tapAndWait(t, 'Save');
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.text('New lesson'), findsOneWidget);
    expect(store.lessons, isEmpty);
  });

  testWidgets('NaN price is rejected', (t) async {
    await open(t, DateTime(2026, 10, 27, 18));
    await pickAyse(t);
    await t.enterText(find.widgetWithText(TextField, 'Price'), 'NaN');
    await tapAndWait(t, 'Save');
    expect(find.text('Enter a valid price'), findsOneWidget);
    expect(store.lessons, isEmpty);
  });

  testWidgets('preset student is pre-selected with their default price', (t) async {
    await open(t, DateTime(2026, 10, 27, 18), presetStudentId: 's1');
    expect(find.text('New lesson'), findsOneWidget);
    // The dropdown shows the pre-selected student and the price came from their default.
    expect(find.text('Ayşe'), findsOneWidget);
    expect(find.text('500.00'), findsOneWidget);
  });

  testWidgets('duration quick chips set the lesson length', (t) async {
    await open(t, DateTime(2026, 10, 27, 18), presetStudentId: 's1');
    await t.tap(find.text('90 min'));
    await t.pumpAndSettle();
    await tapAndWait(t, 'Save');
    expect(store.lessons.single.end.difference(store.lessons.single.start).inMinutes, 90);
  });
}

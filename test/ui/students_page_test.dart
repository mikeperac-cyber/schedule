import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';
import 'package:lesson_scheduler/student_colors.dart';
import 'package:lesson_scheduler/ui/student_color_ui.dart';
import 'package:lesson_scheduler/ui/students_page.dart';

import '../failing_storage.dart';

void main() {
  late Directory dir;
  late ScheduleStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('students_ui');
    store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')), now: () => DateTime(2026, 10, 24, 12));
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> seed(WidgetTester t) => t.runAsync(() async {
        await store.upsertStudent(
            Student(id: 's1', name: 'Ayşe', phone: '555', defaultPrice: 500, color: studentColorPalette[3]));
        await store.upsertLesson(Lesson(
            id: 'l1', studentId: 's1', start: DateTime(2026, 10, 20, 18), end: DateTime(2026, 10, 20, 19), price: 500));
      });

  Future<void> show(WidgetTester t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: StudentsPage(store: store))));
    await t.pumpAndSettle();
  }

  // Taps something whose handler writes to disk, then waits for the store's post-save notification.
  Future<void> tapAndWait(WidgetTester t, Finder f) async {
    await t.runAsync(() async {
      final saved = Completer<void>();
      void done() => saved.isCompleted ? null : saved.complete();
      store.addListener(done);
      await t.tap(f);
      // Dialog routes only finish popping (and so resume the handler) as frames are pumped.
      for (var i = 0; i < 100 && !saved.isCompleted; i++) {
        await t.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      store.removeListener(done);
    });
    await t.pumpAndSettle();
  }

  testWidgets('shows owed amount', (t) async {
    await seed(t);
    await show(t);
    expect(find.textContaining('₺500.00'), findsWidgets);
  });

  testWidgets('marking paid clears owed', (t) async {
    await seed(t);
    await show(t);
    await t.tap(find.text('Ayşe'));
    await t.pumpAndSettle();
    await tapAndWait(t, find.byType(Checkbox));
    expect(store.lessons.single.paid, isTrue);
    expect(find.textContaining('₺0.00'), findsOneWidget);
  });

  testWidgets('delete confirms with lesson count', (t) async {
    await seed(t);
    await show(t);
    await t.tap(find.byIcon(Icons.delete));
    await t.pumpAndSettle();
    expect(find.textContaining('and their 1 lessons'), findsOneWidget);
    await tapAndWait(t, find.widgetWithText(FilledButton, 'Delete'));
    expect(store.students, isEmpty);
    expect(store.lessons, isEmpty);
  });

  testWidgets('blank name cannot be saved', (t) async {
    await show(t);
    await t.tap(find.byIcon(Icons.add));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Name is required'), findsOneWidget);
    expect(store.students, isEmpty);
  });

  testWidgets('empty list explains how to add a student', (t) async {
    await show(t);
    expect(find.text('No students yet — click + to add one'), findsOneWidget);
  });

  testWidgets('rows show the expand arrow and button tooltips', (t) async {
    await seed(t);
    await show(t);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
    expect(find.byTooltip('Schedule lesson'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsOneWidget);
    expect(find.byTooltip('Delete'), findsOneWidget);
  });

  testWidgets('schedule button opens the lesson dialog pre-filled with the student', (t) async {
    await seed(t);
    await show(t);
    await t.tap(find.byTooltip('Schedule lesson'));
    await t.pumpAndSettle();
    expect(find.text('New lesson'), findsOneWidget);
    // The student is pre-selected and their default price is already in the price field.
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Ayşe')), findsOneWidget);
    expect(find.text('500.00'), findsOneWidget);
  });

  testWidgets('row shows the next upcoming lesson', (t) async {
    await seed(t);
    await t.runAsync(() => store.upsertLesson(Lesson(
        id: 'l2', studentId: 's1', start: DateTime(2026, 10, 30, 18), end: DateTime(2026, 10, 30, 19), price: 500)));
    await show(t);
    expect(find.textContaining('Next: 30 Oct 18:00'), findsOneWidget);
    await t.tap(find.text('Ayşe'));
    await t.pumpAndSettle();
    expect(find.text('Upcoming lessons'), findsOneWidget);
  });

  testWidgets('row shows the student color dot', (t) async {
    await seed(t);
    await show(t);
    final dot = t.widget<StudentColorDot>(find.byKey(const ValueKey('student-dot-s1')));
    expect(dot.student?.color, studentColorPalette[3]);
  });

  testWidgets('dialog requires choosing a color', (t) async {
    await show(t);
    await t.tap(find.byIcon(Icons.add));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Name'), 'Bob');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Choose a color'), findsOneWidget);
    expect(store.students, isEmpty);
  });

  testWidgets('dialog saves the chosen color', (t) async {
    await show(t);
    await t.tap(find.byIcon(Icons.add));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Name'), 'Bob');
    await t.tap(find.byKey(ValueKey('student-color-${studentColorPalette[4]}')));
    await t.pumpAndSettle();
    await tapAndWait(t, find.text('Save'));
    expect(store.students.single.color, studentColorPalette[4]);
  });

  testWidgets('a failed save shows a message and leaves the lesson unpaid', (t) async {
    final fs = FailingStorage(File('${dir.path}/fail.json'));
    store = ScheduleStore(fs, now: () => DateTime(2026, 10, 24, 12));
    await seed(t);
    fs.fail = true;
    await show(t);
    await t.tap(find.text('Ayşe'));
    await t.pumpAndSettle();
    await tapAndWait(t, find.byType(Checkbox));
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(store.lessons.single.paid, isFalse);
  });

  testWidgets('student dialog rejects NaN price', (t) async {
    await show(t);
    await t.tap(find.byIcon(Icons.add));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Name'), 'Bob');
    await t.enterText(find.widgetWithText(TextFormField, 'Default price'), 'NaN');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Enter a valid price'), findsOneWidget);
    expect(store.students, isEmpty);
  });

  testWidgets('student dialog shows a failed save and stays open', (t) async {
    final fs = FailingStorage(File('${dir.path}/fail.json'))..fail = true;
    store = ScheduleStore(fs);
    await show(t);
    await t.tap(find.byIcon(Icons.add));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Name'), 'Bob');
    await t.tap(find.byKey(ValueKey('student-color-${studentColorPalette[0]}')));
    await t.pumpAndSettle();
    await tapAndWait(t, find.text('Save'));
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.text('Add student'), findsOneWidget);
    expect(store.students, isEmpty);
  });
}

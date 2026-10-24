import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';
import 'package:lesson_scheduler/ui/students_page.dart';

void main() {
  late Directory dir;
  late ScheduleStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('students_ui');
    store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')), now: () => DateTime(2026, 10, 24, 12));
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> seed(WidgetTester t) => t.runAsync(() async {
        await store.upsertStudent(Student(id: 's1', name: 'Ayşe', phone: '555', defaultPrice: 500));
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
}

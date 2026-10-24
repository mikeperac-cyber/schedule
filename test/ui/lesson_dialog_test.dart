import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';
import 'package:lesson_scheduler/ui/lesson_dialog.dart';

void main() {
  late Directory dir;
  late ScheduleStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lesson_ui');
    store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')));
    await store.upsertStudent(Student(id: 's1', name: 'Ayşe', defaultPrice: 500));
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> open(WidgetTester t, DateTime start) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(onPressed: () => showLessonDialog(c, store, start: start), child: const Text('open')),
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
}

import 'dart:io';

import 'package:calendar_view/calendar_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';
import 'package:lesson_scheduler/ui/home_page.dart';

void main() {
  testWidgets('home renders month and week views and the students tab', (t) async {
    final dir = (await t.runAsync(() => Directory.systemTemp.createTemp("home_ui")))!;
    addTearDown(() => dir.delete(recursive: true));
    final store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')));
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(MaterialApp(home: HomePage(store: store)));
    await t.pumpAndSettle();
    await t.tap(find.text('Week'));
    await t.pumpAndSettle();
    expect(find.byType(WeekView<Lesson>), findsOneWidget);
    await t.tap(find.text('Month'));
    await t.pumpAndSettle();
    await t.tap(find.text('Students'));
    await t.pumpAndSettle();
  });

  testWidgets('month: tapping a busy day cell opens a new lesson, not the existing one', (t) async {
    final dir = (await t.runAsync(() => Directory.systemTemp.createTemp("home_ui")))!;
    addTearDown(() => dir.delete(recursive: true));
    final store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')));
    final n = DateTime.now();
    await t.runAsync(() async {
      await store.upsertStudent(Student(id: 's1', name: 'Ayse'));
      await store.upsertLesson(Lesson(
          id: 'l1', studentId: 's1', start: DateTime(n.year, n.month, 15, 10), end: DateTime(n.year, n.month, 15, 11), price: 0));
    });
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(MaterialApp(home: HomePage(store: store)));
    await t.pumpAndSettle();
    await t.tap(find.text('15').first); // day number, outside the lesson tile
    await t.pumpAndSettle();
    expect(find.text('New lesson'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('month view fits the whole month in the window', (t) async {
    final dir = (await t.runAsync(() => Directory.systemTemp.createTemp("home_ui")))!;
    addTearDown(() => dir.delete(recursive: true));
    final store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')));
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(MaterialApp(home: HomePage(store: store)));
    await t.pumpAndSettle();
    final n = DateTime.now();
    // The month's last day sits in the bottom row; it must be built and on screen.
    final last = t.getRect(find.text('${DateUtils.getDaysInMonth(n.year, n.month)}').last);
    expect(last.top, greaterThan(600));
    expect(last.bottom, lessThan(900));
  });
}

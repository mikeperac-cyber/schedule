import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/reminder_service.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';

void main() {
  test('a lesson 10 minutes out is notified exactly once across two ticks', () async {
    final dir = Directory.systemTemp.createTempSync('reminder_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final now = DateTime(2026, 10, 24, 9);
    final store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')), now: () => now);
    await store.load();
    await store.upsertStudent(Student(id: 's1', name: 'Ann'));
    await store.upsertLesson(Lesson(
        id: 'l1', studentId: 's1', start: now.add(const Duration(minutes: 10)), end: now.add(const Duration(minutes: 70)), price: 30));

    final notified = <String>[];
    final service = ReminderService(store, notify: (l) => notified.add(l.id), now: () => now);
    service.tick();
    service.tick();

    expect(notified, ['l1']);
  });
}

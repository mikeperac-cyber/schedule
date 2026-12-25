import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';
import 'package:lesson_scheduler/student_colors.dart';

import 'failing_storage.dart';

void main() {
  late Directory dir;
  late File file;
  final now = DateTime(2026, 10, 24, 9);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('store_test');
    file = File('${dir.path}/data.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<ScheduleStore> open([DateTime? at]) async {
    final s = ScheduleStore(JsonStorage(file), now: () => at ?? now);
    await s.load();
    return s;
  }

  Lesson template() => Lesson(
      id: 't', studentId: 's1', start: DateTime(2026, 10, 27, 18), end: DateTime(2026, 10, 27, 19), price: 30, notes: 'n');

  Future<ScheduleStore> withSeries() async {
    final s = await open();
    await s.upsertStudent(Student(id: 's1', name: 'Ann', color: studentColorPalette[0]));
    await s.addWeeklySeries(template());
    return s;
  }

  test('open-ended series fills 16 weeks', () async {
    final s = await withSeries();
    expect(s.lessons.length, 16);
    expect(s.lessons.last.start, DateTime(2027, 2, 9, 18));
    expect(s.lessons.map((l) => l.seriesId).toSet().length, 1);
    expect(s.lessons.first.seriesId, isNotNull);
  });

  test('top-up after time passes', () async {
    await withSeries();
    final s = await open(now.add(const Duration(days: 28)));
    expect(s.lessons.length, 20);
    expect(s.lessons.map((l) => l.start).toSet().length, 20);
  });

  test('edit this only', () async {
    final s = await withSeries();
    final l = s.lessons[2];
    await s.updateLessonInSeries(
        Lesson(id: l.id, studentId: l.studentId, start: DateTime(2026, 11, 10, 17), end: DateTime(2026, 11, 10, 18), price: 30, seriesId: l.seriesId),
        SeriesScope.thisOnly);
    final hours = s.lessons.map((x) => x.start.hour).toList();
    expect(hours.where((h) => h == 17).length, 1);
    expect(hours.where((h) => h == 18).length, 15);
  });

  test('edit this and following keeps past paid flags', () async {
    final s = await withSeries();
    final l1 = s.lessons[0];
    l1.paid = true;
    await s.upsertLesson(l1);
    final l3 = s.lessons[2];
    await s.updateLessonInSeries(
        Lesson(id: l3.id, studentId: l3.studentId, start: DateTime(2026, 11, 10, 19), end: DateTime(2026, 11, 10, 20), price: 30, seriesId: l3.seriesId),
        SeriesScope.thisAndFollowing);
    final ls = s.lessons;
    expect(ls.length, 16);
    expect(ls.take(2).map((l) => l.start.hour), [18, 18]);
    expect(ls.skip(2).map((l) => l.start.hour).toSet(), {19});
    expect(ls[0].paid, isTrue);
    expect(ls.last.start, DateTime(2027, 2, 9, 19));
    // top-up must not duplicate after a shifted edit
    final again = await open();
    expect(again.lessons.length, 16);
  });

  test('delete this and following stops top-up', () async {
    final s = await withSeries();
    await s.deleteLesson(s.lessons[4], SeriesScope.thisAndFollowing);
    expect(s.lessons.length, 4);
    final later = await open(now.add(const Duration(days: 120)));
    later.topUpSeries();
    expect(later.lessons.length, 4);
  });

  test('delete this only is not re-created', () async {
    final s = await withSeries();
    await s.deleteLesson(s.lessons[4], SeriesScope.thisOnly);
    final again = await open();
    expect(again.lessons.length, 15);
  });

  test('delete student removes their lessons', () async {
    final s = await open();
    await s.upsertStudent(Student(id: 's1', name: 'Ann'));
    await s.upsertStudent(Student(id: 's2', name: 'Bob'));
    for (var i = 0; i < 3; i++) {
      await s.upsertLesson(Lesson(id: 'a$i', studentId: 's1', start: DateTime(2026, 11, 1 + i, 10), end: DateTime(2026, 11, 1 + i, 11), price: 1));
    }
    await s.upsertLesson(Lesson(id: 'b', studentId: 's2', start: DateTime(2026, 11, 5, 10), end: DateTime(2026, 11, 5, 11), price: 1));
    expect(s.lessonCountFor('s1'), 3);
    await s.deleteStudent('s1');
    expect(s.lessons.length, 1);
    expect(s.lessons.every((l) => s.studentById(l.studentId) != null), isTrue);
  });

  test('load gives students without a color the next palette color', () async {
    await JsonStorage(file).save(ScheduleData(students: [
      Student(id: 's1', name: 'Ann'),
      Student(id: 's2', name: 'Bob'),
    ], lessons: []));
    final s = await open();
    expect(s.students.map((x) => x.color), [studentColorPalette[0], studentColorPalette[1]]);
    expect((await open()).students.map((x) => x.color),
        [studentColorPalette[0], studentColorPalette[1]]);
  });

  test('load keeps existing colors when filling in missing ones', () async {
    await JsonStorage(file).save(ScheduleData(students: [
      Student(id: 's1', name: 'Ann', color: studentColorPalette[2]),
      Student(id: 's2', name: 'Bob'),
    ], lessons: []));
    final s = await open();
    expect(s.students[0].color, studentColorPalette[2]);
    expect(s.students[1].color, studentColorPalette[0]);
  });

  test('load with nothing to top up leaves the backup alone', () async {
    await withSeries();
    final bak = File('${file.path}.bak').readAsStringSync();
    await open();
    expect(File('${file.path}.bak').readAsStringSync(), bak);
  });

  test('corrupt data file is restored from backup and written back', () async {
    final s = await open();
    await s.upsertStudent(Student(id: 's1', name: 'Ann'));
    await s.upsertStudent(Student(id: 's2', name: 'Bob')); // .bak now holds Ann
    file.writeAsStringSync('{not json');
    final again = await open();
    expect(again.students.single.name, 'Ann');
    expect(again.loadWarning, contains('backup'));
    expect((await open()).students.single.name, 'Ann');
  });

  test('failed save surfaces the error and leaves the store unchanged', () async {
    final fs = FailingStorage(file);
    final s = ScheduleStore(fs, now: () => now);
    await s.load();
    await s.upsertStudent(Student(id: 's1', name: 'Ann'));
    fs.fail = true;
    await expectLater(s.addWeeklySeries(template()), throwsA(isA<FileSystemException>()));
    expect(s.lessons, isEmpty);
    fs.fail = false;
    await s.addWeeklySeries(template());
    expect(s.lessons.length, 16);
  });

  test('concurrent saves all persist', () async {
    final s = await open();
    await s.upsertStudent(Student(id: 's1', name: 'Ann'));
    await Future.wait([
      for (var i = 0; i < 5; i++)
        s.upsertLesson(Lesson(id: 'c$i', studentId: 's1', start: DateTime(2026, 11, 1 + i, 10), end: DateTime(2026, 11, 1 + i, 11), price: 1)),
    ]);
    expect((await open()).lessons.length, 5);
  });

  test('series until a date includes the lesson on that date', () async {
    final s = await open();
    await s.upsertStudent(Student(id: 's1', name: 'Ann'));
    await s.addWeeklySeries(template(), until: DateTime(2026, 11, 10));
    expect(s.lessons.map((l) => l.start.day), [27, 3, 10]);
  });

  test('changes persist', () async {
    final s = await withSeries();
    final again = await open();
    expect(again.students.single.name, 'Ann');
    expect(again.lessons.map((l) => l.start), s.lessons.map((l) => l.start));
  });

  test('deleting a student also drops their weekly series', () async {
    final s = await withSeries();
    await s.deleteStudent('s1');
    expect(s.lessons, isEmpty);
    final raw = File('${file.path}').readAsStringSync();
    expect(raw, isNot(contains('seriesId')));
  });

  test('load drops series entries without lessons', () async {
    await JsonStorage(file).save(ScheduleData(students: [], lessons: [], series: {
      's1': SeriesInfo(generatedThrough: DateTime(2026, 1, 1)),
    }));
    final s = await open();
    expect(s.lessons, isEmpty);
    final raw = File('${file.path}').readAsStringSync();
    expect(raw, isNot(contains('s1')));
  });
}

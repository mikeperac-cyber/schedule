import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/storage.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('storage_test');
    file = File('${dir.path}/data.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  ScheduleData sample(String studentName) => ScheduleData(
        students: [Student(id: 's1', name: studentName)],
        lessons: [
          Lesson(id: 'l1', studentId: 's1', start: DateTime(2026, 1, 1, 10), end: DateTime(2026, 1, 1, 11), price: 20),
          Lesson(id: 'l2', studentId: 's1', start: DateTime(2026, 1, 2, 10), end: DateTime(2026, 1, 2, 11), price: 25, paid: true),
        ],
      );

  test('missing file loads empty', () async {
    final s = JsonStorage(file);
    final d = await s.load();
    expect(d.students, isEmpty);
    expect(d.lessons, isEmpty);
    expect(s.loadWarning, isNull);
  });

  test('save then load roundtrip', () async {
    final s = JsonStorage(file);
    await s.save(sample('Ann'));
    final d = await JsonStorage(file).load();
    expect(d.students.single.name, 'Ann');
    expect(d.lessons.map((l) => l.id), ['l1', 'l2']);
    expect(d.lessons[1].paid, isTrue);
  });

  test('save keeps previous file as .bak', () async {
    final s = JsonStorage(file);
    await s.save(sample('First'));
    await s.save(sample('Second'));
    expect(File('${file.path}.bak').readAsStringSync(), contains('First'));
    expect(file.readAsStringSync(), contains('Second'));
  });

  test('corrupt file is preserved and reported', () async {
    file.writeAsStringSync('{not json');
    final s = JsonStorage(file);
    final d = await s.load();
    expect(d.students, isEmpty);
    expect(d.lessons, isEmpty);
    expect(s.loadWarning, isNotNull);
    expect(file.existsSync(), isFalse);
    final moved = dir.listSync().whereType<File>().singleWhere((f) => f.path.contains('data.corrupt-'));
    expect(s.loadWarning, contains(moved.uri.pathSegments.last));
    expect(moved.readAsStringSync(), '{not json');
  });

  File movedFile(String prefix) => dir.listSync().whereType<File>().singleWhere((f) => f.path.contains(prefix));

  test('corrupt file with a good .bak restores the backup', () async {
    await JsonStorage(File('${file.path}.bak')).save(sample('Backup'));
    file.writeAsStringSync('{not json');
    final s = JsonStorage(file);
    final d = await s.load();
    expect(d.students.single.name, 'Backup');
    expect(s.restoredFromBackup, isTrue);
    expect(s.loadWarning, contains('backup'));
    expect(s.loadWarning, contains(movedFile('data.corrupt-').uri.pathSegments.last));
  });

  test('corrupt file and corrupt .bak are both preserved', () async {
    file.writeAsStringSync('{not json');
    File('${file.path}.bak').writeAsStringSync('bad bak');
    final s = JsonStorage(file);
    final d = await s.load();
    expect(d.students, isEmpty);
    expect(s.restoredFromBackup, isFalse);
    expect(movedFile('data.corrupt-').readAsStringSync(), '{not json');
    expect(movedFile('data.bak-corrupt-').readAsStringSync(), 'bad bak');
    expect(s.loadWarning, contains(movedFile('data.bak-corrupt-').uri.pathSegments.last));
  });

  test('invalid UTF-8 is quarantined', () async {
    file.writeAsBytesSync([0x7b, 0xff, 0xfe, 0x7d]);
    final s = JsonStorage(file);
    final d = await s.load();
    expect(d.students, isEmpty);
    expect(s.loadWarning, isNotNull);
    expect(movedFile('data.corrupt-').readAsBytesSync(), [0x7b, 0xff, 0xfe, 0x7d]);
  });

  test('unknown version is quarantined', () async {
    file.writeAsStringSync('{"version": 2}');
    final s = JsonStorage(file);
    final d = await s.load();
    expect(d.students, isEmpty);
    expect(d.lessons, isEmpty);
    expect(s.loadWarning, isNotNull);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';

class ScheduleData {
  final List<Student> students;
  final List<Lesson> lessons;
  ScheduleData({required this.students, required this.lessons});
}

class JsonStorage {
  final File file;
  String? loadWarning;

  JsonStorage(this.file);

  static Future<JsonStorage> openDefault() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}LessonScheduler');
    await dir.create(recursive: true);
    return JsonStorage(File('${dir.path}${Platform.pathSeparator}data.json'));
  }

  Future<ScheduleData> load() async {
    if (!await file.exists()) return ScheduleData(students: [], lessons: []);
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return ScheduleData(
        students: [for (final s in j['students'] as List) Student.fromJson(s as Map<String, dynamic>)],
        lessons: [for (final l in j['lessons'] as List) Lesson.fromJson(l as Map<String, dynamic>)],
      );
    } on FormatException catch (e) {
      return _quarantine(e);
    } on TypeError catch (e) {
      return _quarantine(e);
    } on ArgumentError catch (e) {
      return _quarantine(e);
    }
  }

  // Move the bad file aside so the next save cannot overwrite it.
  Future<ScheduleData> _quarantine(Object error) async {
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final moved = '${file.parent.path}${Platform.pathSeparator}data.corrupt-$stamp.json';
    await file.rename(moved);
    loadWarning = 'Could not read the data file ($error). It was saved as $moved and a fresh schedule was started.';
    return ScheduleData(students: [], lessons: []);
  }

  Future<void> save(ScheduleData d) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      'version': 1,
      'students': d.students.map((s) => s.toJson()).toList(),
      'lessons': d.lessons.map((l) => l.toJson()).toList(),
    }));
    if (await file.exists()) await file.copy('${file.path}.bak');
    await tmp.rename(file.path);
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Recurrence bookkeeping for one weekly series.
class SeriesInfo {
  /// Last allowed occurrence; null = open-ended.
  DateTime? until;

  /// Start of the last occurrence ever generated (so deleted ones are not re-created).
  DateTime generatedThrough;

  SeriesInfo({this.until, required this.generatedThrough});

  Map<String, dynamic> toJson() => {
        'until': until?.toIso8601String(),
        'generatedThrough': generatedThrough.toIso8601String(),
      };

  factory SeriesInfo.fromJson(Map<String, dynamic> j) => SeriesInfo(
        until: j['until'] == null ? null : DateTime.parse(j['until'] as String),
        generatedThrough: DateTime.parse(j['generatedThrough'] as String),
      );
}

class ScheduleData {
  final List<Student> students;
  final List<Lesson> lessons;
  final Map<String, SeriesInfo> series;
  ScheduleData({required this.students, required this.lessons, Map<String, SeriesInfo>? series})
      : series = series ?? {};
}

class JsonStorage {
  final File file;
  String? loadWarning;
  bool restoredFromBackup = false;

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
      return await _read(file);
    } catch (e) {
      if (!_isBadData(e)) rethrow;
      return _quarantine(e);
    }
  }

  static bool _isBadData(Object e) => e is FormatException || e is TypeError || e is ArgumentError;

  // utf8.decode (not readAsString) so bad bytes raise FormatException.
  Future<ScheduleData> _read(File f) async {
    final j = jsonDecode(utf8.decode(await f.readAsBytes())) as Map<String, dynamic>;
    // Tolerate files written before the version field existed; reject unknown versions.
    final version = j['version'];
    if (version != null && version != 1) throw FormatException('Unsupported data version: $version');
    return ScheduleData(
      students: [for (final s in j['students'] as List) Student.fromJson(s as Map<String, dynamic>)],
      lessons: [for (final l in j['lessons'] as List) Lesson.fromJson(l as Map<String, dynamic>)],
      series: {
        for (final e in (j['series'] as Map<String, dynamic>? ?? {}).entries)
          e.key: SeriesInfo.fromJson(e.value as Map<String, dynamic>),
      },
    );
  }

  String _aside(String prefix, String stamp) => '${file.parent.path}${Platform.pathSeparator}$prefix-$stamp.json';

  // Move the bad file aside so the next save cannot overwrite it, then fall back to the backup.
  Future<ScheduleData> _quarantine(Object error) async {
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final moved = _aside('data.corrupt', stamp);
    await file.rename(moved);
    final bak = File('${file.path}.bak');
    if (await bak.exists()) {
      try {
        final d = await _read(bak);
        restoredFromBackup = true;
        loadWarning = 'Could not read the data file ($error). It was saved as $moved and your schedule was restored from the backup (${bak.path}).';
        return d;
      } catch (e) {
        if (!_isBadData(e)) rethrow;
      }
      // Later saves overwrite .bak, so keep a copy of it too.
      final bakMoved = _aside('data.bak-corrupt', stamp);
      try {
        await bak.copy(bakMoved);
      } catch (_) {
        // The .bak was unreadable; nothing more we can preserve.
      }
      loadWarning = 'Could not read the data file ($error) or its backup. They were saved as $moved and $bakMoved and a fresh schedule was started.';
    } else {
      loadWarning = 'Could not read the data file ($error). It was saved as $moved and a fresh schedule was started.';
    }
    return ScheduleData(students: [], lessons: []);
  }

  Future<void> save(ScheduleData d) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
        jsonEncode({
          'version': 1,
          'students': d.students.map((s) => s.toJson()).toList(),
          'lessons': d.lessons.map((l) => l.toJson()).toList(),
          'series': d.series.map((k, v) => MapEntry(k, v.toJson())),
        }),
        flush: true);
    if (await file.exists()) await file.copy('${file.path}.bak');
    // OneDrive can briefly lock the file, so retry the rename a few times.
    for (var retries = 3;; retries--) {
      try {
        await tmp.rename(file.path);
        return;
      } on FileSystemException {
        if (retries == 0) {
          // Give up: remove the temp file so it does not linger.
          try {
            await tmp.delete();
          } catch (_) {}
          rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  }
}

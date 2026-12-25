import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';
import 'recurrence.dart';
import 'storage.dart';
import 'student_colors.dart';

enum SeriesScope { thisOnly, thisAndFollowing }

class ScheduleStore extends ChangeNotifier {
  final JsonStorage storage;
  final DateTime Function() now;
  String? loadWarning;

  final List<Student> _students = [];
  final List<Lesson> _lessons = [];
  final Map<String, SeriesInfo> _series = {};
  Future<void> _pending = Future.value();

  ScheduleStore(this.storage, {this.now = DateTime.now});

  List<Student> get students => List.unmodifiable(_students);
  List<Lesson> get lessons => List.unmodifiable([..._lessons]..sort((a, b) => a.start.compareTo(b.start)));

  Student? studentById(String id) {
    for (final s in _students) {
      if (s.id == id) return s;
    }
    return null;
  }

  int lessonCountFor(String studentId) => _lessons.where((l) => l.studentId == studentId).length;

  DateTime get _horizon {
    final n = now();
    return DateTime(n.year, n.month, n.day + 16 * 7, n.hour, n.minute);
  }

  Future<void> load() async {
    final d = await storage.load();
    loadWarning = storage.loadWarning;
    _students..clear()..addAll(d.students);
    _lessons..clear()..addAll(d.lessons);
    _series..clear()..addAll(d.series);
    // Saving only when something changed keeps data.json.bak one real edit behind.
    final toppedUp = topUpSeries();
    final colored = _assignMissingColors();
    final pruned = _pruneEmptySeries();
    if (toppedUp || colored || pruned || storage.restoredFromBackup) return _commit(() {});
    notifyListeners();
  }

  /// Gives students saved before colors existed the next unused palette color.
  bool _assignMissingColors() {
    final used = {for (final s in _students) if (s.color != null) s.color!};
    var next = 0;
    var changed = false;
    for (final s in _students) {
      if (s.color != null) continue;
      var color = studentColorPalette[next % studentColorPalette.length];
      for (var tries = 0; tries < studentColorPalette.length && used.contains(color); tries++) {
        next++;
        color = studentColorPalette[next % studentColorPalette.length];
      }
      if (used.contains(color)) {
        // Palette exhausted; reuse the first color rather than duplicating one.
        color = studentColorPalette.first;
      }
      s.color = color;
      used.add(color);
      next++;
      changed = true;
    }
    return changed;
  }

  /// Drops series that no longer have any lessons (e.g. after deleting a student).
  bool _pruneEmptySeries() {
    var removed = false;
    for (final sid in _series.keys.toList()) {
      if (!_lessons.any((l) => l.seriesId == sid)) {
        _series.remove(sid);
        removed = true;
      }
    }
    return removed;
  }

  /// Applies [change] and saves, one at a time; if the save fails the change is rolled back and the error rethrown.
  Future<void> _commit(void Function() change) {
    final run = _pending.then((_) async {
      final students = [..._students], lessons = [..._lessons];
      final series = {for (final e in _series.entries) e.key: SeriesInfo(until: e.value.until, generatedThrough: e.value.generatedThrough)};
      change();
      try {
        await storage.save(ScheduleData(students: _students, lessons: _lessons, series: _series));
      } catch (_) {
        _students..clear()..addAll(students);
        _lessons..clear()..addAll(lessons);
        _series..clear()..addAll(series);
        rethrow;
      } finally {
        notifyListeners();
      }
    });
    _pending = run.catchError((_) {});
    return run;
  }

  Future<void> upsertStudent(Student s) => _commit(() {
        final i = _students.indexWhere((x) => x.id == s.id);
        i < 0 ? _students.add(s) : _students[i] = s;
      });

  Future<void> deleteStudent(String id) => _commit(() {
        _students.removeWhere((s) => s.id == id);
        _lessons.removeWhere((l) => l.studentId == id);
        _pruneEmptySeries();
      });

  Future<void> upsertLesson(Lesson l) => _commit(() => _upsertLesson(l));

  void _upsertLesson(Lesson l) {
    final i = _lessons.indexWhere((x) => x.id == l.id);
    i < 0 ? _lessons.add(l) : _lessons[i] = l;
  }

  /// [until] is the last day of the series (inclusive).
  Future<void> addWeeklySeries(Lesson template, {DateTime? until}) => _commit(() {
        final sid = const Uuid().v4();
        _series[sid] = SeriesInfo(until: until == null ? null : DateTime(until.year, until.month, until.day, 23, 59), generatedThrough: template.start);
        _lessons.add(_copy(template, id: template.id, seriesId: sid));
        topUpSeries();
      });

  Future<void> updateLessonInSeries(Lesson edited, SeriesScope scope) => _commit(() {
        final i = _lessons.indexWhere((x) => x.id == edited.id);
        final sid = i < 0 ? null : _lessons[i].seriesId;
        if (sid == null || scope == SeriesScope.thisOnly) return _upsertLesson(edited);
        final original = _lessons[i];
        final delta = edited.start.difference(original.start);
        final length = edited.end.difference(edited.start);
        for (var k = 0; k < _lessons.length; k++) {
          final l = _lessons[k];
          if (l.seriesId != sid || l.start.isBefore(original.start)) continue;
          final start = l.start.add(delta);
          _lessons[k] = _copy(l, start: start, end: start.add(length), studentId: edited.studentId, price: edited.price, notes: edited.notes);
        }
        _lessons[_lessons.indexWhere((x) => x.id == edited.id)] = _copy(edited, seriesId: sid);
        _series[sid]!.generatedThrough = _series[sid]!.generatedThrough.add(delta);
      });

  Future<void> deleteLesson(Lesson l, SeriesScope scope) => _commit(() {
        final sid = l.seriesId;
        if (sid == null || scope == SeriesScope.thisOnly) {
          _lessons.removeWhere((x) => x.id == l.id);
        } else {
          _lessons.removeWhere((x) => x.seriesId == sid && !x.start.isBefore(l.start));
          _series[sid]?.until = l.start.subtract(const Duration(minutes: 1));
        }
        _pruneEmptySeries();
      });

  /// Generates missing weekly occurrences up to 16 weeks ahead; true if any were added. Does not save; callers commit.
  bool topUpSeries() {
    final horizon = _horizon;
    var added = false;
    for (final e in _series.entries) {
      final mine = _lessons.where((l) => l.seriesId == e.key);
      if (mine.isEmpty) continue;
      final latest = mine.reduce((a, b) => a.start.isAfter(b.start) ? a : b);
      final info = e.value;
      final limit = info.until != null && info.until!.isBefore(horizon) ? info.until! : horizon;
      final g = info.generatedThrough;
      final first = DateTime(g.year, g.month, g.day + 7, latest.start.hour, latest.start.minute);
      for (final s in weeklyOccurrences(first, limit)) {
        _lessons.add(_copy(latest, id: const Uuid().v4(), start: s, end: s.add(latest.end.difference(latest.start)), paid: false));
        info.generatedThrough = s;
        added = true;
      }
    }
    return added;
  }

  // New object each time so Lesson's end-after-start check always runs.
  Lesson _copy(Lesson l, {String? id, String? studentId, DateTime? start, DateTime? end, double? price, bool? paid, String? notes, String? seriesId}) => Lesson(
        id: id ?? l.id,
        studentId: studentId ?? l.studentId,
        start: start ?? l.start,
        end: end ?? l.end,
        price: price ?? l.price,
        paid: paid ?? l.paid,
        notes: notes ?? l.notes,
        seriesId: seriesId ?? l.seriesId,
      );
}

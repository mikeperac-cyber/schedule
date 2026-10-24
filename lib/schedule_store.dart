import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';
import 'recurrence.dart';
import 'storage.dart';

enum SeriesScope { thisOnly, thisAndFollowing }

class ScheduleStore extends ChangeNotifier {
  final JsonStorage storage;
  final DateTime Function() now;
  String? loadWarning;

  final List<Student> _students = [];
  final List<Lesson> _lessons = [];
  final Map<String, SeriesInfo> _series = {};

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
    topUpSeries();
    await _commit();
  }

  Future<void> _commit() async {
    await storage.save(ScheduleData(students: _students, lessons: _lessons, series: _series));
    notifyListeners();
  }

  Future<void> upsertStudent(Student s) async {
    final i = _students.indexWhere((x) => x.id == s.id);
    i < 0 ? _students.add(s) : _students[i] = s;
    await _commit();
  }

  Future<void> deleteStudent(String id) async {
    _students.removeWhere((s) => s.id == id);
    _lessons.removeWhere((l) => l.studentId == id);
    await _commit();
  }

  Future<void> upsertLesson(Lesson l) async {
    final i = _lessons.indexWhere((x) => x.id == l.id);
    i < 0 ? _lessons.add(l) : _lessons[i] = l;
    await _commit();
  }

  Future<void> addWeeklySeries(Lesson template, {DateTime? until}) async {
    final sid = const Uuid().v4();
    _series[sid] = SeriesInfo(until: until, generatedThrough: template.start);
    _lessons.add(_copy(template, id: template.id, seriesId: sid));
    topUpSeries();
    await _commit();
  }

  Future<void> updateLessonInSeries(Lesson edited, SeriesScope scope) async {
    final i = _lessons.indexWhere((x) => x.id == edited.id);
    final sid = i < 0 ? null : _lessons[i].seriesId;
    if (sid == null || scope == SeriesScope.thisOnly) return upsertLesson(edited);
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
    await _commit();
  }

  Future<void> deleteLesson(Lesson l, SeriesScope scope) async {
    final sid = l.seriesId;
    if (sid == null || scope == SeriesScope.thisOnly) {
      _lessons.removeWhere((x) => x.id == l.id);
    } else {
      _lessons.removeWhere((x) => x.seriesId == sid && !x.start.isBefore(l.start));
      _series[sid]?.until = l.start.subtract(const Duration(minutes: 1));
    }
    await _commit();
  }

  /// Generates missing weekly occurrences up to 16 weeks ahead. Does not save; callers commit.
  void topUpSeries() {
    final horizon = _horizon;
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
      }
    }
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

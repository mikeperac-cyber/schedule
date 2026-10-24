import 'models.dart';

/// Lessons in [all] that overlap [candidate] (touching ends do not clash).
List<Lesson> findClashes(Lesson candidate, Iterable<Lesson> all) => all
    .where((b) =>
        b.id != candidate.id &&
        candidate.start.isBefore(b.end) &&
        b.start.isBefore(candidate.end))
    .toList();

/// Lessons starting within [lead] from [now] that have not been notified yet.
List<Lesson> dueReminders(Iterable<Lesson> all, DateTime now, Set<String> alreadyNotified,
        {Duration lead = const Duration(minutes: 15)}) =>
    all
        .where((l) =>
            now.isBefore(l.start) &&
            l.start.difference(now) <= lead &&
            !alreadyNotified.contains(l.id))
        .toList();

/// Total price of the student's unpaid lessons that have already started.
double owedBy(String studentId, Iterable<Lesson> all, DateTime now) => all
    .where((l) => l.studentId == studentId && !l.paid && !l.start.isAfter(now))
    .fold(0.0, (sum, l) => sum + l.price);

/// Parses a typed price ("500,50" or "500.50"); null unless finite and not negative.
double? parsePrice(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v != null && v.isFinite && v >= 0 ? v : null;
}

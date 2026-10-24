import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';
import 'package:lesson_scheduler/rules.dart';

Lesson l(String id, DateTime s, int mins, {bool paid = false, double price = 500, String sid = 's1'}) =>
    Lesson(id: id, studentId: sid, start: s, end: s.add(Duration(minutes: mins)), price: price, paid: paid);

void main() {
  final d = DateTime(2026, 10, 24, 10);

  test('overlap is a clash', () {
    expect(findClashes(l('a', d, 60), [l('b', d.add(const Duration(minutes: 30)), 60)]).length, 1);
  });
  test('back to back is not a clash', () {
    expect(findClashes(l('a', d, 60), [l('b', d.add(const Duration(hours: 1)), 60)]), isEmpty);
  });
  test('editing a lesson does not clash with itself', () {
    expect(findClashes(l('a', d, 60), [l('a', d, 60)]), isEmpty);
  });

  final six = DateTime(2026, 10, 24, 18);
  test('reminder within 15 min', () {
    final x = l('a', six, 60);
    expect(dueReminders([x], DateTime(2026, 10, 24, 17, 50), {}), [x]);
  });
  test('no reminder for started lesson', () {
    expect(dueReminders([l('a', six, 60)], DateTime(2026, 10, 24, 18, 1), {}), isEmpty);
  });
  test('no duplicate reminder', () {
    expect(dueReminders([l('a', six, 60)], DateTime(2026, 10, 24, 17, 50), {'a'}), isEmpty);
  });

  test('owed counts only past unpaid', () {
    final now = DateTime(2026, 10, 24, 12);
    final all = [
      l('p1', DateTime(2026, 10, 20, 10), 60),
      l('p2', DateTime(2026, 10, 21, 10), 60, paid: true),
      l('f1', DateTime(2026, 10, 30, 10), 60),
    ];
    expect(owedBy('s1', all, now), 500.0);
  });

  test('parsePrice accepts finite non-negative numbers only', () {
    for (final bad in ['NaN', '-5', 'Infinity', '-Infinity', '', 'abc']) {
      expect(parsePrice(bad), isNull, reason: bad);
    }
    expect(parsePrice(' 500,50 '), 500.5);
    expect(parsePrice('0'), 0);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/recurrence.dart';

void main() {
  test('weekly across year end keeps time', () {
    expect(weeklyOccurrences(DateTime(2026, 12, 29, 18), DateTime(2027, 1, 13)),
        [DateTime(2026, 12, 29, 18), DateTime(2027, 1, 5, 18), DateTime(2027, 1, 12, 18)]);
  });

  test('until before first returns empty', () {
    expect(weeklyOccurrences(DateTime(2026, 12, 29, 18), DateTime(2026, 12, 28)), isEmpty);
  });
}

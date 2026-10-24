import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/models.dart';

void main() {
  test('lesson json roundtrip', () {
    final l = Lesson(
      id: 'l1',
      studentId: 's1',
      start: DateTime(2026, 10, 27, 18),
      end: DateTime(2026, 10, 27, 19),
      price: 450,
      paid: true,
      notes: 'n',
      seriesId: 's1',
    );
    final r = Lesson.fromJson(l.toJson());
    expect(r.id, l.id);
    expect(r.studentId, l.studentId);
    expect(r.start, l.start);
    expect(r.end, l.end);
    expect(r.price, l.price);
    expect(r.paid, true);
    expect(r.notes, 'n');
    expect(r.seriesId, 's1');
  });

  test('student json roundtrip', () {
    final s = Student(
        id: 's1', name: 'Ann', phone: '555', notes: 'x', defaultPrice: 500);
    final r = Student.fromJson(s.toJson());
    expect(r.id, 's1');
    expect(r.name, 'Ann');
    expect(r.phone, '555');
    expect(r.notes, 'x');
    expect(r.defaultPrice, 500);
  });

  test('lesson end before start throws', () {
    final t = DateTime(2026, 10, 27, 18);
    expect(
        () => Lesson(id: 'l', studentId: 's', start: t, end: t, price: 0),
        throwsArgumentError);
  });

  test('blank student name throws', () {
    expect(() => Student(id: 's', name: '  '), throwsArgumentError);
  });
}

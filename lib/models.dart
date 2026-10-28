class Student {
  final String id;
  String name;
  String phone;
  String notes;
  double defaultPrice;
  int? color;

  Student({
    required this.id,
    required this.name,
    this.phone = '',
    this.notes = '',
    this.defaultPrice = 0,
    this.color,
  }) {
    if (name.trim().isEmpty) throw ArgumentError('Student name must not be blank');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'notes': notes,
        'defaultPrice': defaultPrice,
        'color': color,
      };

  factory Student.fromJson(Map<String, dynamic> j) => Student(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        defaultPrice: (j['defaultPrice'] as num? ?? 0).toDouble(),
        color: (j['color'] as num?)?.toInt(),
      );
}

class Lesson {
  final String id;
  String studentId;
  DateTime start;
  DateTime end;
  double price;
  bool paid;
  String notes;
  String? seriesId;

  Lesson({
    required this.id,
    required this.studentId,
    required this.start,
    required this.end,
    required this.price,
    this.paid = false,
    this.notes = '',
    this.seriesId,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Lesson end must be after start');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'studentId': studentId,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'price': price,
        'paid': paid,
        'notes': notes,
        'seriesId': seriesId,
      };

  factory Lesson.fromJson(Map<String, dynamic> j) => Lesson(
        id: j['id'] as String,
        studentId: j['studentId'] as String,
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
        price: (j['price'] as num).toDouble(),
        paid: j['paid'] as bool? ?? false,
        notes: j['notes'] as String? ?? '',
        seriesId: j['seriesId'] as String?,
      );
}

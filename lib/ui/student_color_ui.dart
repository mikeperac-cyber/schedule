import 'package:flutter/material.dart';

import '../models.dart';
import '../student_colors.dart';

Color studentColor(Student? student) => Color(student?.color ?? fallbackStudentColor);

class StudentColorDot extends StatelessWidget {
  final Student? student;
  final double size;

  const StudentColorDot({super.key, required this.student, this.size = 12});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: studentColor(student), shape: BoxShape.circle),
      );
}

import 'dart:io';

import 'package:lesson_scheduler/storage.dart';

/// JsonStorage whose save throws while [fail] is true.
class FailingStorage extends JsonStorage {
  bool fail = false;
  FailingStorage(super.file);

  @override
  Future<void> save(ScheduleData d) async {
    if (fail) throw const FileSystemException('locked');
    return super.save(d);
  }
}

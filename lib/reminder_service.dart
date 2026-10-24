import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:local_notifier/local_notifier.dart';

import 'models.dart';
import 'rules.dart';
import 'schedule_store.dart';

/// Shows a Windows notification once per lesson, 15 minutes before it starts.
class ReminderService {
  final ScheduleStore store;
  final DateTime Function() now;
  late final void Function(Lesson) _notify;
  final Set<String> _notified = {};
  Timer? _timer;

  ReminderService(this.store, {void Function(Lesson)? notify, this.now = DateTime.now}) {
    _notify = notify ?? _showNotification;
  }

  void start() {
    tick();
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => tick());
  }

  void dispose() => _timer?.cancel();

  @visibleForTesting
  void tick() {
    for (final l in dueReminders(store.lessons, now(), _notified)) {
      _notified.add(l.id);
      _notify(l);
    }
  }

  void _showNotification(Lesson l) {
    final name = store.studentById(l.studentId)?.name ?? 'Lesson';
    LocalNotification(title: '$name at ${DateFormat.Hm().format(l.start)}', body: l.notes).show();
  }
}

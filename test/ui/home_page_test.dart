import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesson_scheduler/schedule_store.dart';
import 'package:lesson_scheduler/storage.dart';
import 'package:lesson_scheduler/ui/home_page.dart';

void main() {
  testWidgets('home renders month and week views and the students tab', (t) async {
    final dir = (await t.runAsync(() => Directory.systemTemp.createTemp("home_ui")))!;
    addTearDown(() => dir.delete(recursive: true));
    final store = ScheduleStore(JsonStorage(File('${dir.path}/data.json')));
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(MaterialApp(home: HomePage(store: store)));
    await t.pumpAndSettle();
    await t.tap(find.text('Week'));
    await t.pumpAndSettle();
    await t.tap(find.text('Month'));
    await t.pumpAndSettle();
    await t.tap(find.text('Students'));
    await t.pumpAndSettle();
  });
}

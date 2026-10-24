import 'package:calendar_view/calendar_view.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import '../schedule_store.dart';
import 'lesson_dialog.dart';
import 'students_page.dart';

class HomePage extends StatefulWidget {
  final ScheduleStore store;
  const HomePage({super.key, required this.store});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  bool _week = false;
  final _events = EventController<Lesson>();

  ScheduleStore get store => widget.store;

  @override
  void dispose() {
    _events.dispose();
    super.dispose();
  }

  void _syncEvents() {
    _events
      ..removeWhere((_) => true)
      ..addAll([
        for (final l in store.lessons)
          CalendarEventData<Lesson>(
            title: '${store.studentById(l.studentId)?.name ?? '?'}${l.paid ? ' ✓' : ''}',
            date: l.start,
            startTime: l.start,
            endTime: l.end,
            event: l,
          ),
      ]);
  }

  void _add(DateTime start) => showLessonDialog(context, store, start: start, onAddStudent: () => setState(() => _tab = 1));

  void _edit(CalendarEventData<Object?> e) =>
      showLessonDialog(context, store, existing: e.event as Lesson, onAddStudent: () => setState(() => _tab = 1));

  Widget _calendar() => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          _syncEvents();
          return Column(children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Month')),
                  ButtonSegment(value: true, label: Text('Week')),
                ],
                selected: {_week},
                onSelectionChanged: (s) => setState(() => _week = s.first),
              ),
            ),
            Expanded(
              child: _week
                  ? WeekView<Lesson>(
                      controller: _events,
                      onDateTap: _add,
                      onEventTap: (events, _) => _edit(events.first),
                    )
                  // MonthView sizes cells from the screen width unless told the real width.
                  : LayoutBuilder(
                      builder: (context, box) => MonthView<Lesson>(
                        controller: _events,
                        width: box.maxWidth,
                        // Rows share the height left under the header, so the whole month is visible.
                        monthViewStyle: const MonthViewStyle(useAvailableVerticalSpace: true),
                        // MonthView passes these callbacks Object?-typed events, hence the cast in _edit.
                        monthViewBuilders: MonthViewBuilders(
                          // Tile taps hit onEventTap first, so a cell tap is always "new lesson".
                          onCellTap: (_, date) => _add(DateTime(date.year, date.month, date.day, 18)),
                          onEventTap: (e, _) => _edit(e),
                        ),
                      ),
                    ),
            ),
          ]);
        },
      );

  @override
  Widget build(BuildContext context) {
    return CalendarControllerProvider<Lesson>(
      controller: _events,
      child: Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            labelType: NavigationRailLabelType.all,
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.calendar_month), label: Text('Calendar')),
              NavigationRailDestination(icon: Icon(Icons.people), label: Text('Students')),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _tab == 0 ? _calendar() : StudentsPage(store: store)),
        ]),
      ),
    );
  }
}

import 'package:calendar_view/calendar_view.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../schedule_store.dart';
import 'lesson_dialog.dart';
import 'student_color_ui.dart';
import 'students_page.dart';

/// Calendar tab: 0 = month, 1 = week, 2 = day.
class HomePage extends StatefulWidget {
  final ScheduleStore store;
  const HomePage({super.key, required this.store});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  int _view = 0;
  final _events = EventController<Lesson>();
  // Each view keeps its own key so the Today button can drive it.
  final _monthKey = GlobalKey<MonthViewState<Lesson>>();
  final _weekKey = GlobalKey<WeekViewState<Lesson>>();
  final _dayKey = GlobalKey<DayViewState<Lesson>>();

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
            // The start time in the title keeps month tiles scannable at a glance.
            title: '${DateFormat.Hm().format(l.start)} ${store.studentById(l.studentId)?.name ?? '?'}${l.paid ? ' ✓' : ''}',
            date: l.start,
            startTime: l.start,
            endTime: l.end,
            event: l,
            color: studentColor(store.studentById(l.studentId)),
          ),
      ]);
  }

  void _add(DateTime start) => showLessonDialog(context, store, start: start, onAddStudent: () => setState(() => _tab = 1));

  void _edit(CalendarEventData<Object?> e) =>
      showLessonDialog(context, store, existing: e.event as Lesson, onAddStudent: () => setState(() => _tab = 1));

  void _goToday() {
    final now = DateTime.now();
    switch (_view) {
      case 1:
        _weekKey.currentState?.jumpToWeek(now);
      case 2:
        _dayKey.currentState?.jumpToDate(now);
      default:
        _monthKey.currentState?.jumpToMonth(now);
    }
  }

  // Week and day view tiles: student color background, white text, rounded corners.
  Widget _eventTile(DateTime date, List<CalendarEventData<Lesson>> events, Rect boundary,
      DateTime startDuration, DateTime endDuration) {
    if (events.isEmpty) return const SizedBox.shrink();
    final e = events.first;
    return RoundedEventTile(
      borderRadius: BorderRadius.circular(6),
      backgroundColor: e.color,
      padding: const EdgeInsets.all(6),
      margin: const EdgeInsets.all(2),
      title: e.title,
      titleStyle: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
      totalEvents: events.length - 1,
    );
  }

  Widget _calendar() => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          _syncEvents();
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(children: [
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, icon: Icon(Icons.calendar_month), label: Text('Month')),
                    ButtonSegment(value: 1, icon: Icon(Icons.view_week), label: Text('Week')),
                    ButtonSegment(value: 2, icon: Icon(Icons.view_day), label: Text('Day')),
                  ],
                  selected: {_view},
                  onSelectionChanged: (s) => setState(() => _view = s.first),
                ),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: _goToday,
                  icon: const Icon(Icons.today),
                  label: const Text('Today'),
                ),
              ]),
            ),
            Expanded(
              child: switch (_view) {
                1 => WeekView<Lesson>(
                    key: _weekKey,
                    controller: _events,
                    eventTileBuilder: _eventTile,
                    // The red now-line in every column, and start scrolled to the working day.
                    showLiveTimeLineInAllDays: true,
                    scrollOffset: 7 * 60.0,
                    onDateTap: _add,
                    onEventTap: (events, _) => _edit(events.first),
                  ),
                2 => DayView<Lesson>(
                    key: _dayKey,
                    controller: _events,
                    eventTileBuilder: _eventTile,
                    showLiveTimeLineInAllDays: true,
                    // DayView's default heightPerMinute is 0.7, so 7:00 is 294px down.
                    scrollOffset: 7 * 60.0 * 0.7,
                    onDateTap: _add,
                    onEventTap: (events, _) => _edit(events.first),
                  ),
                // MonthView sizes cells from the screen width unless told the real width.
                _ => LayoutBuilder(
                    builder: (context, box) => MonthView<Lesson>(
                      key: _monthKey,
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
              },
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

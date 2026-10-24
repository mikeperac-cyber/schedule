# Lesson Scheduler Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Flutter Windows desktop app to schedule private lessons: calendar, recurring lessons, students, payments, clash warnings and reminder popups.

**Architecture:** Pure-Dart core (models, JSON storage, recurrence, clash/reminder rules) behind one `ScheduleStore extends ChangeNotifier`; Flutter UI listens with `ListenableBuilder` (no state-management package). All data in one JSON file saved atomically after every change.

**Tech Stack:** Flutter 3.47 / Dart 3.13 (installed), packages `calendar_view` (month/week views), `path_provider` (Documents folder), `local_notifier` (Windows toasts), `uuid` (ids), `intl` (date/money formatting). Tests: `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-10-24-lesson-scheduler-design.md`

## Global Constraints

- Platform: Windows only (`flutter create --platforms=windows`). Project root = `C:\Users\MIKE\Documents\SCHEDULE`, package name `lesson_scheduler`.
- Data file: `<Documents>\LessonScheduler\data.json`; backup `data.json.bak`.
- Open-ended recurring series are filled **16 weeks** ahead.
- Reminder lead time: **15 minutes**, once per lesson.
- Money shown with `₺`, two decimals (`NumberFormat.currency(symbol: '₺')`).
- Back-to-back lessons (one ends exactly when the next starts) are **not** a clash.
- Lesson end must be after start; student name must be non-empty.
- No new dependency beyond the five listed above.

## Review Focus

1. **Back-to-back lessons** (10:00–11:00 then 11:00–12:00) — must not warn. Pinned in Task 4.
2. **Corrupt or hand-edited data file** — app must start, must not overwrite the bad file, must tell the user. Pinned in Task 2.
3. **Weekly recurrence across month/year end** (e.g. 2026-12-29 → 2027-01-05) keeps the same wall-clock time. Pinned in Task 3.
4. **Deleting a student who has lessons** — must not leave lessons pointing at a missing student. Pinned in Task 3.
5. **Reminders on app start / every tick** — never fire for lessons already started, never fire twice. Pinned in Task 4.

---

## File Structure

```
lib/
  main.dart                 app entry, load store, start reminder service
  models.dart               Student, Lesson (+ JSON)
  storage.dart              JsonStorage: load/save data.json atomically
  recurrence.dart           weeklyOccurrences()
  rules.dart                findClashes(), dueReminders(), owedBy()
  schedule_store.dart       ScheduleStore (ChangeNotifier): all mutations + autosave
  reminder_service.dart     Timer + local_notifier glue
  ui/home_page.dart         month/week toggle, Students tab
  ui/lesson_dialog.dart     add/edit lesson, recurrence, clash prompt, series scope prompt
  ui/students_page.dart     list, add/edit/delete student, owed totals
test/  (one file per lib file, same name + _test.dart)
```

---

### Task 1: Project scaffold + models

**Files:**
- Create: Flutter project in repo root; `lib/models.dart`
- Test: `test/models_test.dart`

**Interfaces:**
- Produces:
  - `class Student { final String id; String name; String phone; String notes; double defaultPrice; Map<String,dynamic> toJson(); factory Student.fromJson(Map<String,dynamic>); }`
  - `class Lesson { final String id; String studentId; DateTime start; DateTime end; double price; bool paid; String notes; String? seriesId; ...toJson/fromJson }`
  - Constructors throw `ArgumentError` when `Student.name.trim().isEmpty` or `!Lesson.end.isAfter(start)`.
  - DateTimes serialized as local ISO-8601 strings (`toIso8601String()` / `DateTime.parse`).

- [ ] **Step 1: Scaffold**

```bash
flutter create --platforms=windows --project-name lesson_scheduler .
flutter pub add calendar_view path_provider local_notifier uuid intl
git init
```
Delete the generated counter test `test/widget_test.dart`.

- [ ] **Step 2: Write failing tests** in `test/models_test.dart`:
  - `lesson json roundtrip` — Lesson with `seriesId: 's1'`, `paid: true`, start `DateTime(2026,10,27,18)` → `Lesson.fromJson(l.toJson())` has equal fields.
  - `student json roundtrip` — same for Student with `defaultPrice: 500`.
  - `lesson end before start throws` — `expect(() => Lesson(..., start: t, end: t), throwsArgumentError)`.
  - `blank student name throws` — name `'  '` → `throwsArgumentError`.
- [ ] **Step 3:** `flutter test test/models_test.dart` → FAIL (models.dart missing).
- [ ] **Step 4:** Implement `lib/models.dart` per Interfaces.
- [ ] **Step 5:** `flutter test test/models_test.dart` → PASS.
- [ ] **Step 6: Commit** `git add -A && git commit -m "feat: scaffold app and data models"`

---

### Task 2: JSON storage

**Files:**
- Create: `lib/storage.dart`
- Test: `test/storage_test.dart`

**Interfaces:**
- Consumes: `Student`, `Lesson` (Task 1).
- Produces:
  - `class ScheduleData { final List<Student> students; final List<Lesson> lessons; }`
  - `class JsonStorage { JsonStorage(File file); Future<ScheduleData> load(); Future<void> save(ScheduleData d); String? loadWarning; }`
  - `static Future<JsonStorage> openDefault()` → `<getApplicationDocumentsDirectory()>/LessonScheduler/data.json`, creating the folder.
- File format: `{"version":1,"students":[...],"lessons":[...]}`.

- [ ] **Step 1: Write failing tests** (use `Directory.systemTemp.createTempSync()`):
  - `missing file loads empty` — `load()` returns empty lists, `loadWarning == null`.
  - `save then load roundtrip` — 1 student, 2 lessons survive.
  - `save keeps previous file as .bak` — save twice; `data.json.bak` contains the first save.
  - `corrupt file is preserved and reported` — write `'{not json'` to data.json; `load()` returns empty, `loadWarning` is non-null and names the moved file, original content now exists at `data.corrupt-<timestamp>.json`, and `data.json` no longer exists (so the next save can't destroy it).
- [ ] **Step 2:** run `flutter test test/storage_test.dart` → FAIL.
- [ ] **Step 3: Implement.** `save`: write to `data.json.tmp`, copy existing `data.json` → `.bak`, then `tmp.rename(data.json)`. `load`: catch `FormatException`, `TypeError` and `ArgumentError` (invalid lesson/student from Task 1) from parsing, rename the bad file, set `loadWarning`.
- [ ] **Step 4:** run tests → PASS.
- [ ] **Step 5: Commit** `feat: atomic JSON storage with backup and corrupt-file guard`

---

### Task 3: Recurrence + ScheduleStore

**Files:**
- Create: `lib/recurrence.dart`, `lib/schedule_store.dart`
- Modify: `lib/storage.dart` (add `Map<String, DateTime?> series` to `ScheduleData` and the JSON)
- Test: `test/recurrence_test.dart`, `test/schedule_store_test.dart`

**Interfaces:**
- Consumes: models (Task 1), `JsonStorage`, `ScheduleData` (Task 2).
- Produces:
  - `List<DateTime> weeklyOccurrences(DateTime first, DateTime until)` — `first` and every +7 days ≤ `until`, built with `DateTime(y, m, d + 7*i, h, min)` (never `add(Duration(days: 7))`).
  - `enum SeriesScope { thisOnly, thisAndFollowing }`
  - `class ScheduleStore extends ChangeNotifier`:
    - `ScheduleStore(JsonStorage storage, {DateTime Function() now = DateTime.now})`
    - `Future<void> load()` — loads, then `topUpSeries()`; exposes `String? loadWarning`.
    - `List<Student> get students`, `List<Lesson> get lessons` (unmodifiable, lessons sorted by start), `Student? studentById(String id)`
    - `Future<void> upsertStudent(Student s)`
    - `Future<void> deleteStudent(String id)` — removes student **and all their lessons**.
    - `int lessonCountFor(String studentId)` (for the delete confirmation text)
    - `Future<void> upsertLesson(Lesson l)`
    - `Future<void> addWeeklySeries(Lesson template, {DateTime? until})` — new `seriesId`; `until ?? now + 16 weeks`; stores `seriesUntil` per series (nullable = open-ended) in the JSON (add `"series": {id: untilIso|null}` to the storage format, bump nothing else).
    - `Future<void> updateLessonInSeries(Lesson edited, SeriesScope scope)` — `thisAndFollowing`: apply the same start/end time-of-day shift, student, price and notes to every lesson in the series with `start >= original.start`; `paid` is never changed on other lessons.
    - `Future<void> deleteLesson(Lesson l, SeriesScope scope)` — `thisAndFollowing` also sets the series' until to just before `l.start` so top-up won't recreate them.
    - `void topUpSeries()` — for open-ended series, add missing occurrences up to `now + 16 weeks`.
    - Every mutation calls `storage.save(...)` then `notifyListeners()`.

- [ ] **Step 1: Write failing tests** `test/recurrence_test.dart`:
  - `weekly across year end keeps time` — `weeklyOccurrences(DateTime(2026,12,29,18), DateTime(2027,1,13))` == `[2026-12-29 18:00, 2027-01-05 18:00, 2027-01-12 18:00]`.
  - `until before first returns empty` — until < first → `[]`.
- [ ] **Step 2: Write failing tests** `test/schedule_store_test.dart` (temp-dir `JsonStorage`, fixed `now = DateTime(2026,10,24,9)`):
  - `open-ended series fills 16 weeks` — series starting 2026-10-27 18:00 → 16 lessons (last 2027-02-09, within now + 16 weeks); all share one `seriesId`.
  - `top-up after time passes` — reload store with `now` 4 weeks later → lesson count grows, no duplicate starts.
  - `edit this only` — change one occurrence's time; others unchanged.
  - `edit this and following keeps past paid flags` — mark occurrence 1 paid, edit occurrence 3 to 19:00 `thisAndFollowing` → occurrences 1–2 at 18:00, 3+ at 19:00, occurrence 1 still paid.
  - `delete this and following stops top-up` — delete from occurrence 5, call `topUpSeries()` with later `now` → still 4 lessons.
  - `delete student removes their lessons` — student with 3 lessons + another student with 1 → after delete, `lessons.length == 1` and every lesson's `studentId` resolves via `studentById`.
  - `changes persist` — mutate, construct a new store on the same file, `load()`, data matches.
- [ ] **Step 3:** `flutter test test/recurrence_test.dart test/schedule_store_test.dart` → FAIL.
- [ ] **Step 4:** Implement `recurrence.dart`, then `schedule_store.dart` per Interfaces (extend `ScheduleData`/`JsonStorage` with the `series` map; keep Task 2 tests green).
- [ ] **Step 5:** `flutter test` → all PASS.
- [ ] **Step 6: Commit** `feat: schedule store with weekly recurring series`

---

### Task 4: Clash, reminder and payment rules

**Files:**
- Create: `lib/rules.dart`
- Test: `test/rules_test.dart`

**Interfaces:**
- Consumes: `Lesson` (Task 1).
- Produces (pure functions, no Flutter imports):
  - `List<Lesson> findClashes(Lesson candidate, Iterable<Lesson> all)` — overlap iff `a.start < b.end && b.start < a.end`, excluding `candidate.id`.
  - `List<Lesson> dueReminders(Iterable<Lesson> all, DateTime now, Set<String> alreadyNotified, {Duration lead = const Duration(minutes: 15)})` — lessons with `now < start && start - now <= lead` and id not in `alreadyNotified`.
  - `double owedBy(String studentId, Iterable<Lesson> all, DateTime now)` — sum of `price` for that student's unpaid lessons with `start <= now`.

- [ ] **Step 1: Write failing tests:**
  - `overlap is a clash` — 10:00–11:00 vs 10:30–11:30 → 1 clash.
  - `back to back is not a clash` — 10:00–11:00 vs 11:00–12:00 → empty.
  - `editing a lesson does not clash with itself` — same id, same times → empty.
  - `reminder within 15 min` — now 17:50, lesson 18:00 → returned.
  - `no reminder for started lesson` — now 18:01, lesson 18:00 → empty (covers app start mid-lesson).
  - `no duplicate reminder` — id in `alreadyNotified` → empty.
  - `owed counts only past unpaid` — past unpaid 500, past paid 500, future unpaid 500 → `500.0`.
- [ ] **Step 2:** `flutter test test/rules_test.dart` → FAIL.
- [ ] **Step 3:** Implement `lib/rules.dart`.
- [ ] **Step 4:** run → PASS.
- [ ] **Step 5: Commit** `feat: clash, reminder and owed-amount rules`

---

### Task 5: Calendar home + lesson dialog

**Files:**
- Create: `lib/ui/home_page.dart`, `lib/ui/lesson_dialog.dart`
- Modify: `lib/main.dart` (replace template)
- Test: `test/ui/lesson_dialog_test.dart`

**Interfaces:**
- Consumes: `ScheduleStore` (Task 3), `findClashes` (Task 4).
- Produces:
  - `main()`: `WidgetsFlutterBinding.ensureInitialized()`, `store = ScheduleStore(await JsonStorage.openDefault())`, `await store.load()`, `runApp(LessonApp(store: store))`. If `store.loadWarning != null`, show it in a `SnackBar`/`AlertDialog` on first frame.
  - `class HomePage extends StatelessWidget { final ScheduleStore store; }` — `NavigationRail` with Calendar / Students; Calendar has a `SegmentedButton` Month | Week rendering `calendar_view`'s `MonthView` / `WeekView`, fed by an `EventController` rebuilt from `store.lessons` inside `ListenableBuilder(listenable: store)`. Event title = student name (+ " ✓" when paid). Tap empty cell/slot → `showLessonDialog(context, store, start: tapped)`; tap event → `showLessonDialog(context, store, existing: lesson)`.
  - `Future<void> showLessonDialog(BuildContext c, ScheduleStore store, {Lesson? existing, DateTime? start})` — fields: student dropdown (required), date, start time, duration (default 60 min), price (prefilled from student), paid checkbox, notes, "Repeat weekly" checkbox + optional end date (new lessons only). On Save: validate; if `findClashes` non-empty show "Clashes with: <student hh:mm–hh:mm>…" with **Cancel** / **Save anyway**; if `existing?.seriesId != null` ask **This lesson** / **This and following**. Delete button for existing lessons uses the same scope prompt.
  - If no students exist, the dialog shows "Add a student first" with a button to the Students tab.

- [ ] **Step 1: Write failing widget tests** (`test/ui/lesson_dialog_test.dart`, store on temp dir with one student "Ayşe", price 500):
  - `saving a new lesson adds it` — open dialog with `start: DateTime(2026,10,27,18)`, pick Ayşe, tap Save → `store.lessons.length == 1`, `price == 500`.
  - `clash prompts and cancel keeps store unchanged` — existing 18:00–19:00; new 18:30 → text `Save anyway` visible; tap Cancel → still 1 lesson.
  - `save anyway adds clashing lesson` — same, tap Save anyway → 2 lessons.
- [ ] **Step 2:** `flutter test test/ui` → FAIL.
- [ ] **Step 3:** Implement `main.dart`, `home_page.dart`, `lesson_dialog.dart` per Interfaces.
- [ ] **Step 4:** `flutter test` → all PASS.
- [ ] **Step 5: Manual check:** `flutter run -d windows` → month and week views show; add a lesson by clicking a slot; add a weekly series and see it in following weeks; close and reopen app → lessons still there.
- [ ] **Step 6: Commit** `feat: calendar views and lesson editor with clash warning`

---

### Task 6: Students page + payments

**Files:**
- Create: `lib/ui/students_page.dart`
- Modify: `lib/ui/home_page.dart` (wire the Students destination)
- Test: `test/ui/students_page_test.dart`

**Interfaces:**
- Consumes: `ScheduleStore` (Task 3), `owedBy` (Task 4).
- Produces: `class StudentsPage extends StatelessWidget { final ScheduleStore store; }` — list of students, each row: name, phone, `Owed: ₺x` (red when > 0). Add/Edit via a dialog (name, phone, default price, notes). Expanding a row lists that student's past unpaid lessons with a checkbox each to mark paid (`store.upsertLesson`). Delete asks "Delete <name> and their N lessons?" (N = `lessonCountFor`).

- [ ] **Step 1: Write failing widget tests:**
  - `shows owed amount` — one past unpaid 500 lesson → finds text `₺500.00`.
  - `marking paid clears owed` — tick the lesson checkbox → text `₺0.00`.
  - `delete confirms with lesson count` — tap delete → finds `and their 1 lessons`; confirm → `store.students` empty and `store.lessons` empty.
  - `blank name cannot be saved` — add dialog with empty name, Save → validation message shown, `store.students` unchanged.
- [ ] **Step 2:** `flutter test test/ui/students_page_test.dart` → FAIL.
- [ ] **Step 3:** Implement and wire into `HomePage`.
- [ ] **Step 4:** `flutter test` → all PASS.
- [ ] **Step 5: Commit** `feat: students page with owed amounts and payment marking`

---

### Task 7: Reminder popups + release build

**Files:**
- Create: `lib/reminder_service.dart`
- Modify: `lib/main.dart`

**Interfaces:**
- Consumes: `ScheduleStore` (Task 3), `dueReminders` (Task 4).
- Produces: `class ReminderService { ReminderService(ScheduleStore store, {void Function(Lesson) notify}); void start(); void dispose(); }` — `Timer.periodic(Duration(seconds: 30))` calls `dueReminders(store.lessons, DateTime.now(), _notified)`, adds ids to `_notified`, and calls `notify`. Default `notify` shows `LocalNotification(title: '<student> at HH:mm', body: notes)` after `localNotifier.setup(appName: 'Lesson Scheduler')` in `main()`.

- [ ] **Step 1:** Implement `ReminderService` (logic is already tested in Task 4; this is glue). Start it in `main()` after `store.load()`.
- [ ] **Step 2:** `flutter test` → all PASS (nothing regressed).
- [ ] **Step 3: Manual check:** `flutter run -d windows`, add a lesson starting in 10 minutes → a Windows notification appears within 30 s, and only once.
- [ ] **Step 4: Build:** `flutter build windows --release` → `build\windows\x64\runner\Release\lesson_scheduler.exe` launches and shows existing data.
- [ ] **Step 5: Commit** `feat: lesson reminder notifications`

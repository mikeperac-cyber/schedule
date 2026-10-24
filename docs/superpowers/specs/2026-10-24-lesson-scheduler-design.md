# Lesson Scheduler — Design

A Windows desktop app for one teacher to schedule private lessons.

## Decisions (from the user, 2026-10-24)
- Stack: Flutter, Windows desktop target.
- Storage: one local JSON file, no account, no sync.
- v1 features: week/month calendar, recurring lessons, students list, paid/unpaid tracking.
- Alerts: clash warning when lessons overlap; Windows reminder popup before a lesson (only while the app is running).

## Behaviour
- **Students:** name (required), phone, notes, default price per lesson.
- **Lessons:** student, start, end (end must be after start), price (defaults to the student's price), paid flag, notes.
- **Recurring:** "weekly on this weekday/time", with optional end date. Each occurrence is a real lesson
  (so it can be paid, moved or deleted on its own) sharing a `seriesId`. Open-ended series are kept filled
  16 weeks ahead. Edit/delete offers "this lesson only" or "this and following".
- **Calendar:** month view and week view, switchable; click empty slot = new lesson, click lesson = edit.
- **Payments:** per student, "owed" = sum of prices of unpaid lessons that have already started. Currency shown as ₺.
- **Clash:** saving a lesson that overlaps another (back-to-back is not a clash) shows the clashing lessons and
  asks "Save anyway?".
- **Reminder:** Windows notification 15 minutes before each lesson start, once per lesson.
- **Data safety:** saves are atomic and keep the previous file as a backup; an unreadable file is never overwritten.

/// `first` and every +7 calendar days up to and including `until`, keeping wall-clock time across DST.
List<DateTime> weeklyOccurrences(DateTime first, DateTime until) {
  final out = <DateTime>[];
  for (var i = 0;; i++) {
    final d = DateTime(first.year, first.month, first.day + 7 * i, first.hour, first.minute);
    if (d.isAfter(until)) return out;
    out.add(d);
  }
}

import '../models/habit.dart';

/// Pravila za navike: raspored, niz uzastopnih dana, uspješnost.
class HabitLogic {
  HabitLogic._();

  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  static String key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}'
      '${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';

  static bool isScheduled(Habit h, DateTime day) => h.days.contains(day.weekday);

  static bool isDone(Habit h, DateTime day) => h.log.contains(key(day));

  /// Broj uzastopnih zakazanih dana koji su urađeni. Današnji dan koji još
  /// nije urađen ne prekida niz.
  static int currentStreak(Habit h, DateTime now) {
    if (h.days.isEmpty) return 0;
    var d = dayOf(now);
    if (isScheduled(h, d) && !isDone(h, d)) d = d.subtract(const Duration(days: 1));
    var count = 0;
    for (var i = 0; i < 3660; i++) {
      if (isScheduled(h, d)) {
        if (!isDone(h, d)) break;
        count++;
      }
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return count;
  }

  /// Najduži niz ikad.
  static int bestStreak(Habit h, DateTime now) {
    if (h.log.isEmpty || h.days.isEmpty) return 0;
    final first = (h.log.toList()..sort()).first;
    var d = DateTime(
      int.parse(first.substring(0, 4)),
      int.parse(first.substring(4, 6)),
      int.parse(first.substring(6, 8)),
    );
    final end = dayOf(now);
    var best = 0, cur = 0;
    while (!d.isAfter(end)) {
      if (isScheduled(h, d)) {
        if (isDone(h, d)) {
          cur++;
          if (cur > best) best = cur;
        } else if (d != end) {
          cur = 0;
        }
      }
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return best;
  }

  /// Udio urađenih zakazanih dana u posljednjih [days] dana (0.0 do 1.0).
  /// Današnji dan se računa samo ako je već urađen.
  static double rate(Habit h, DateTime now, {int days = 30}) {
    final today = dayOf(now);
    var start = DateTime(today.year, today.month, today.day - days + 1);
    final created = h.createdAt;
    if (created != null && dayOf(created).isAfter(start)) start = dayOf(created);
    var scheduled = 0, done = 0;
    for (var d = start; !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1)) {
      if (!isScheduled(h, d)) continue;
      final ok = isDone(h, d);
      if (d == today && !ok) continue;
      scheduled++;
      if (ok) done++;
    }
    if (scheduled == 0) return 0;
    return done / scheduled;
  }

  /// Navike zakazane za dati dan.
  static List<Habit> dueOn(List<Habit> habits, DateTime day) =>
      habits.where((h) => !h.archived && isScheduled(h, day)).toList();
}

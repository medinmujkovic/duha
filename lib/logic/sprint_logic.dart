import '../models/sprint.dart';
import '../models/task.dart';

/// Tačka na grafikonu napretka sprinta.
class BurnPoint {
  final DateTime day;
  final double remaining;
  const BurnPoint(this.day, this.remaining);
}

class SprintLogic {
  SprintLogic._();

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static int totalDays(Sprint s) => _day(s.end).difference(_day(s.start)).inDays + 1;

  static int daysLeft(Sprint s, DateTime now) {
    final left = _day(s.end).difference(_day(now)).inDays + 1;
    return left.clamp(0, totalDays(s)).toInt();
  }

  static double progress(List<TaskItem> tasks) {
    if (tasks.isEmpty) return 0;
    return tasks.where((t) => t.isDone).length / tasks.length;
  }

  /// Stvarni preostali broj zadataka za svaki dan sprinta do danas.
  static List<BurnPoint> actual(Sprint s, List<TaskItem> tasks, DateTime now) {
    final total = tasks.length;
    final out = <BurnPoint>[];
    final last = _day(now).isBefore(_day(s.end)) ? _day(now) : _day(s.end);
    for (var d = _day(s.start); !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
      final endOfDay = DateTime(d.year, d.month, d.day, 23, 59, 59);
      final done = tasks
          .where((t) => t.isDone && t.completedAt != null && !t.completedAt!.isAfter(endOfDay))
          .length;
      out.add(BurnPoint(d, (total - done).toDouble()));
    }
    return out;
  }

  /// Idealna linija: ravnomjerno od ukupnog broja do nule.
  static List<BurnPoint> ideal(Sprint s, int total) {
    final n = totalDays(s);
    final out = <BurnPoint>[];
    for (var i = 0; i < n; i++) {
      final d = DateTime(s.start.year, s.start.month, s.start.day + i);
      out.add(BurnPoint(d, n == 1 ? 0 : total * (1 - i / (n - 1))));
    }
    return out;
  }
}

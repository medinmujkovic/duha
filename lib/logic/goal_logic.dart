import '../models/habit.dart';
import '../models/project.dart';
import '../models/sprint.dart';
import 'habit_logic.dart';

class GoalLogic {
  GoalLogic._();

  /// Napredak cilja: prosjek ključnih koraka, povezanih projekata i
  /// uspješnosti povezanih navika u posljednjih 30 dana.
  static double progress(
    Goal g, {
    required Map<String, Project> projects,
    required Map<String, Habit> habits,
    required DateTime now,
  }) {
    if (g.achieved) return 1;
    final parts = <double>[];
    if (g.milestones.isNotEmpty) {
      parts.add(g.milestones.where((m) => m.done).length / g.milestones.length);
    }
    for (final id in g.projectIds) {
      final p = projects[id];
      if (p != null) parts.add(p.progress);
    }
    for (final id in g.habitIds) {
      final h = habits[id];
      if (h != null) parts.add(HabitLogic.rate(h, now));
    }
    if (parts.isEmpty) return 0;
    return parts.reduce((a, b) => a + b) / parts.length;
  }
}

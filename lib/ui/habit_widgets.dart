import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../models/habit.dart';

/// Ikona kategorije navike.
IconData habitCategoryIcon(HabitCategory c) => switch (c) {
  HabitCategory.health => Icons.favorite_outline_rounded,
  HabitCategory.fitness => Icons.fitness_center_rounded,
  HabitCategory.mind => Icons.self_improvement_rounded,
  HabitCategory.learning => Icons.menu_book_rounded,
  HabitCategory.work => Icons.work_outline_rounded,
  HabitCategory.home => Icons.home_outlined,
  HabitCategory.social => Icons.people_outline_rounded,
  HabitCategory.finance => Icons.savings_outlined,
  HabitCategory.other => Icons.category_outlined,
};

const weekdayKeys = ['dayMon', 'dayTue', 'dayWed', 'dayThu', 'dayFri', 'daySat', 'daySun'];

/// Kratki nazivi dana, npr. "pon, sri, pet".
String weekdaysLabel(BuildContext context, List<int> days) {
  final base = DateTime(2024, 1, 1); // ponedjeljak
  return ([...days]..sort()).map((d) => DateFormat.E(context.lang).format(base.add(Duration(days: d - 1)))).join(', ');
}

/// Posljednjih 7 dana kao kružići (urađeno, propušteno, nije zakazano).
class WeekDots extends StatelessWidget {
  const WeekDots({super.key, required this.habit, required this.now, this.onTapDay});

  final Habit habit;
  final DateTime now;
  final ValueChanged<DateTime>? onTapDay;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = Color(habit.colorValue);
    final today = HabitLogic.dayOf(now);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 6; i >= 0; i--)
          Builder(
            builder: (context) {
              final d = DateTime(today.year, today.month, today.day - i);
              final scheduled = HabitLogic.isScheduled(habit, d);
              final done = HabitLogic.isDone(habit, d);
              return GestureDetector(
                onTap: onTapDay == null ? null : () => onTapDay!(d),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.tr(weekdayKeys[d.weekday - 1]),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: i == 0 ? cs.onSurface : cs.onSurfaceVariant,
                          fontWeight: i == 0 ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: done ? color : (scheduled ? color.withValues(alpha: 0.12) : Colors.transparent),
                          border: Border.all(
                            color: scheduled ? color.withValues(alpha: done ? 1 : 0.4) : cs.outlineVariant,
                            width: 1.4,
                          ),
                        ),
                        child: done ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Mapa ispunjenosti (kao na GitHubu) za posljednjih [weeks] sedmica.
class HabitHeatmap extends StatelessWidget {
  const HabitHeatmap({super.key, required this.habit, required this.now, this.weeks = 20});

  final Habit habit;
  final DateTime now;
  final int weeks;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = Color(habit.colorValue);
    final today = HabitLogic.dayOf(now);
    final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final start = DateTime(monday.year, monday.month, monday.day - 7 * (weeks - 1));
    return LayoutBuilder(
      builder: (context, c) {
        final cell = ((c.maxWidth - 20) / weeks).clamp(8.0, 18.0).toDouble();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                for (var r = 0; r < 7; r++)
                  SizedBox(
                    height: cell,
                    width: 16,
                    child: r.isEven
                        ? Text(
                            context.tr(weekdayKeys[r]),
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 9),
                          )
                        : null,
                  ),
              ],
            ),
            for (var w = 0; w < weeks; w++)
              Column(
                children: [
                  for (var r = 0; r < 7; r++)
                    Builder(
                      builder: (context) {
                        final d = DateTime(start.year, start.month, start.day + w * 7 + r);
                        final future = d.isAfter(today);
                        final done = HabitLogic.isDone(habit, d);
                        final scheduled = HabitLogic.isScheduled(habit, d);
                        return Container(
                          width: cell - 2,
                          height: cell - 2,
                          margin: const EdgeInsets.all(1),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            color: future
                                ? Colors.transparent
                                : done
                                ? color
                                : scheduled
                                ? cs.surfaceContainer
                                : cs.surfaceContainer.withValues(alpha: 0.4),
                          ),
                        );
                      },
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

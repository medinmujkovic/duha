import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../logic/task_logic.dart';
import '../models/habit.dart';
import '../services/app_data.dart';
import '../ui/confetti.dart';
import '../ui/day_arc.dart';
import '../ui/day_planner.dart';
import '../ui/app_icons.dart';
import '../ui/helpers.dart';
import '../ui/quick_add.dart';
import '../ui/task_tile.dart';
import 'home_shell.dart';
import 'stats_screen.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final now = DateTime.now();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final first = data.displayName.split(' ').first;
    final greetKey = now.hour < 11 ? 'goodMorning' : (now.hour < 18 ? 'goodDay' : 'goodEvening');
    final date = DateFormat(context.lang == 'bs' ? 'EEEE, d. MMMM' : 'EEEE, MMMM d', context.lang).format(now);

    if (!data.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final plan = data.myDayTasks;
    final planKeys = {for (final t in plan) AppData.taskKey(t)};
    // Zadaci iz plana dana se prikazuju samo u planu, ne i u ostalim sekcijama.
    final mine = data.myTasks.where((t) => !planKeys.contains(AppData.taskKey(t))).toList();
    final overdue = mine.where((t) => TaskLogic.isOverdue(t, now)).toList();
    final today = mine.where((t) => TaskLogic.isDueToday(t, now) && !TaskLogic.isOverdue(t, now)).toList();
    final noDate = mine.where((t) => t.dueDate == null).toList();
    final waiting = data.waitingOnOthers;
    final doneToday = data.doneToday.length;
    final habits = data.habitsToday;
    final habitsDone = habits.where((h) => HabitLogic.isDone(h, now)).length;
    final total = plan.length + overdue.length + today.length + doneToday + habits.length;
    final done = doneToday + habitsDone;
    final progress = total == 0 ? 0.0 : done / total;

    // Procjena vremena za sve što je danas na redu.
    final planned = [...plan, ...overdue, ...today].fold<int>(0, (sum, t) => sum + t.estimateMinutes);
    final todayDay = DateTime(now.year, now.month, now.day);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: DayHeader(
                date: date[0].toUpperCase() + date.substring(1),
                greeting: context.tr(greetKey, {'name': first}),
                progress: progress,
                onProgressTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsScreen())),
                progressText: total > 0 && done == total
                    ? context.tr('allClear')
                    : context.tr('todayProgress', {'done': '$done', 'total': '$total'}),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SearchButton(color: Colors.white),
                    if (MediaQuery.sizeOf(context).width < 640) const ProfileButton(),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Material(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => showQuickAdd(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                      child: Row(
                        children: [
                          Icon(Icons.add_circle_rounded, color: cs.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              context.tr('quickAddPrompt'),
                              style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (habits.isNotEmpty)
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader(context.tr('habitsToday'), count: habits.length),
                    SizedBox(
                      // Visina raste s veličinom fonta, da tri reda naziva stanu.
                      height: 44 + 84 * MediaQuery.textScalerOf(context).scale(14) / 14,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [for (final h in habits) _HabitChip(habit: h, now: now)],
                      ),
                    ),
                  ],
                ),
              ),
            SliverList(
              delegate: SliverChildListDelegate([
                if (plan.isNotEmpty) ...[
                  SectionHeader(
                    context.tr('myDay'),
                    count: plan.length,
                    color: cs.primary,
                    trailing: TextButton(onPressed: () => showDayPlanner(context), child: Text(context.tr('planEdit'))),
                  ),
                  for (final t in plan)
                    TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
                ] else if (mine.length >= 3)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                    child: Material(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
                        child: Row(
                          children: [
                            Icon(Icons.wb_twilight_rounded, color: cs.primary),
                            const SizedBox(width: 14),
                            Expanded(child: Text(context.tr('planPrompt'), style: tt.bodyMedium)),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => showDayPlanner(context),
                              child: Text(context.tr('planStart')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (plan.isNotEmpty && mine.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    child: Text(context.tr('otherTasks'), style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                  ),
                TaskListSection(
                  title: context.tr('overdue'),
                  tasks: overdue,
                  color: cs.error,
                  trailing: TextButton.icon(
                    onPressed: () {
                      final moved = [...overdue];
                      fire(context, () => data.repo.reschedule(moved, todayDay));
                      showSnack(context, context.tr('movedAllToday', {'n': '${moved.length}'}));
                    },
                    icon: const Icon(AppIcons.today, size: 18),
                    label: Text(context.tr('moveAllToday')),
                  ),
                ),
                TaskListSection(
                  title: context.tr('dueToday'),
                  tasks: today,
                  color: cs.primary,
                  trailing: planned > 0
                      ? Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(AppIcons.estimate, size: 16, color: cs.onSurfaceVariant),
                              const SizedBox(width: 4),
                              Text(
                                context.tr('plannedTime', {'time': formatMinutes(context, planned)}),
                                style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        )
                      : null,
                ),
                TaskListSection(title: context.tr('noDate'), tasks: noDate),
                if (waiting.isNotEmpty) ...[
                  SectionHeader(context.tr('waitingOthers'), color: cs.tertiary, count: waiting.length),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text(context.tr('waitingOthersHint'), style: tt.bodySmall),
                  ),
                  for (final t in waiting)
                    TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
                ],
                if (plan.isEmpty && overdue.isEmpty && today.isEmpty && noDate.isEmpty && waiting.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: EmptyState(icon: Icons.wb_sunny_outlined, text: context.tr('todayEmpty')),
                  ),
                const SizedBox(height: 120),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitChip extends StatelessWidget {
  const _HabitChip({required this.habit, required this.now});

  final Habit habit;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final done = HabitLogic.isDone(habit, now);
    final color = Color(habit.colorValue);
    final streak = HabitLogic.currentStreak(habit, now);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          final data = context.read<AppData>();
          fire(context, () => data.repo.setHabitDone(habit, now, !done));
          if (!done && (streak + 1) % 7 == 0) celebrate(context);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 124,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: done ? color : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: done ? color : cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(habit.emoji, style: const TextStyle(fontSize: 20)),
                  const Spacer(),
                  if (streak > 0)
                    Text(
                      '🔥 $streak',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: done ? Colors.white : cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                habit.name,
                maxLines: 3,
                overflow: TextOverflow.fade,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: done ? Colors.white : null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

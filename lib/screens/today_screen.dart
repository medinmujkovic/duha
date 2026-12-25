import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../logic/task_logic.dart';
import '../models/habit.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/confetti.dart';
import '../ui/helpers.dart';
import '../ui/quick_add.dart';
import '../ui/task_tile.dart';
import 'home_shell.dart';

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
    final mine = data.myTasks;
    final overdue = mine.where((t) => TaskLogic.isOverdue(t, now)).toList();
    final today = mine.where((t) => TaskLogic.isDueToday(t, now) && !TaskLogic.isOverdue(t, now)).toList();
    final noDate = mine.where((t) => t.dueDate == null).toList();
    final waiting = data.waitingOnOthers;
    final doneToday = data.doneToday.length;
    final habits = data.habitsToday;
    final habitsDone = habits.where((h) => HabitLogic.isDone(h, now)).length;
    final total = overdue.length + today.length + doneToday + habits.length;
    final done = doneToday + habitsDone;
    final progress = total == 0 ? 0.0 : done / total;

    var i = 0;
    List<Widget> section(String label, List<TaskItem> list, {Color? color}) => [
          if (list.isNotEmpty) SectionHeader(label, color: color, count: list.length),
          for (final t in list)
            TaskTile(task: t, space: data.spaceById(t.spaceId), showSpace: true, index: i++),
        ];

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(date[0].toUpperCase() + date.substring(1),
                          style: tt.labelLarge?.copyWith(color: cs.primary)),
                      const SizedBox(height: 2),
                      Text(context.tr(greetKey, {'name': first}), style: tt.headlineMedium),
                    ]),
                  ),
                  if (MediaQuery.sizeOf(context).width < 640) const ProfileButton(),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: AppCard(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                color: cs.primaryContainer.withValues(alpha: 0.55),
                child: Row(children: [
                  ProgressRing(
                    value: progress,
                    size: 64,
                    stroke: 7,
                    child: Text('${(progress * 100).round()}%',
                        style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        total > 0 && done == total
                            ? context.tr('allClear')
                            : context.tr('todayProgress', {'done': '$done', 'total': '$total'}),
                        style: tt.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => showQuickAdd(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(children: [
                            Icon(Icons.add_rounded, size: 18, color: cs.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(context.tr('quickAddHint'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            ),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ).animate().fadeIn(duration: 300.ms).scale(begin: const Offset(0.98, 0.98)),
            ),
            if (habits.isNotEmpty)
              SliverToBoxAdapter(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SectionHeader(context.tr('habitsToday'), count: habits.length),
                  SizedBox(
                    height: 92,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [for (final h in habits) _HabitChip(habit: h, now: now)],
                    ),
                  ),
                ]),
              ),
            SliverList(
              delegate: SliverChildListDelegate([
                ...section(context.tr('overdue'), overdue, color: cs.error),
                ...section(context.tr('dueToday'), today, color: cs.primary),
                ...section(context.tr('noDate'), noDate),
                if (waiting.isNotEmpty) ...[
                  SectionHeader(context.tr('waitingOthers'), color: cs.tertiary, count: waiting.length),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text(context.tr('waitingOthersHint'), style: tt.bodySmall),
                  ),
                  for (final t in waiting)
                    TaskTile(task: t, space: data.spaceById(t.spaceId), showSpace: true, index: i++),
                ],
                if (overdue.isEmpty && today.isEmpty && noDate.isEmpty && waiting.isEmpty)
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
          width: 112,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: done ? color : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: done ? color : cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(habit.emoji, style: const TextStyle(fontSize: 20)),
              const Spacer(),
              if (streak > 0)
                Text('🔥 $streak',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: done ? Colors.white : cs.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        )),
            ]),
            const Spacer(),
            Text(habit.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: done ? Colors.white : null)),
          ]),
        ),
      ),
    );
  }
}

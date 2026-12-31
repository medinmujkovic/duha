import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../logic/task_logic.dart';
import '../models/habit.dart';
import '../services/app_data.dart';
import '../services/settings_controller.dart';
import '../ui/confetti.dart';
import '../ui/day_arc.dart';
import '../ui/day_planner.dart';
import '../ui/app_icons.dart';
import '../ui/helpers.dart';
import '../ui/quick_add.dart';
import '../ui/task_tile.dart';
import 'home_shell.dart';
import 'stats_screen.dart';
import 'rewards_screen.dart';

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

    final settings = context.watch<SettingsController>();
    final tomorrowDay = todayDay.add(const Duration(days: 1));
    final tomorrow = mine
        .where((t) => t.dueDate != null && TaskLogic.dayOf(t.dueDate!) == tomorrowDay && !TaskLogic.isOverdue(t, now))
        .toList();
    final shows = settings.todayShows;

    // Svaki dio ekrana posebno; korisnik bira redoslijed i šta se vidi.
    final sections = <String, List<Widget>>{
      'score': [const ScoreCard()],
      'habits': [
        if (habits.isNotEmpty) ...[
          SectionHeader(context.tr('habitsToday'), count: habits.length),
          SizedBox(
            // Visina raste s veličinom fonta, da tri reda naziva stanu.
            height: 44 + 84 * MediaQuery.textScalerOf(context).scale(14) / 14,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: pagePadding - 4),
              children: [for (final h in habits) _HabitChip(habit: h, now: now)],
            ),
          ),
        ],
      ],
      'plan': [
        if (plan.isNotEmpty) ...[
          SectionHeader(
            context.tr('myDay'),
            count: plan.length,
            color: cs.primary,
            trailing: TextButton(onPressed: () => showDayPlanner(context), child: Text(context.tr('planEdit'))),
          ),
          for (final t in plan)
            TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
        ] else if (mine.isNotEmpty)
          _PlanPrompt(onTap: () => showDayPlanner(context)),
      ],
      'overdue': [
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
      ],
      'today': [
        TaskListSection(
          title: context.tr('dueToday'),
          tasks: today,
          color: cs.primary,
          trailing: planned > 0
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.estimate, size: 16, color: cs.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      context.tr('plannedTime', {'time': formatMinutes(context, planned)}),
                      style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                )
              : null,
        ),
      ],
      'tomorrow': [TaskListSection(title: context.tr('tomorrow'), tasks: tomorrow)],
      'noDate': [TaskListSection(title: context.tr('noDate'), tasks: noDate)],
      'waiting': [
        if (waiting.isNotEmpty) ...[
          SectionHeader(context.tr('waitingOthers'), color: cs.tertiary, count: waiting.length),
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 6),
            child: Text(context.tr('waitingOthersHint'), style: tt.bodySmall),
          ),
          for (final t in waiting)
            TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
        ],
      ],
    };
    final visibleTasks = [
      if (shows('plan')) ...plan,
      if (shows('overdue')) ...overdue,
      if (shows('today')) ...today,
      if (shows('tomorrow')) ...tomorrow,
      if (shows('noDate')) ...noDate,
      if (shows('waiting')) ...waiting,
    ];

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
                    IconButton(
                      tooltip: context.tr('customizeToday'),
                      onPressed: () => showTodayLayout(context),
                      icon: const Icon(Icons.tune_rounded, color: Colors.white),
                    ),
                    const SearchButton(color: Colors.white),
                    if (MediaQuery.sizeOf(context).width < 640) const ProfileButton(),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 0),
                child: Material(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => showQuickAdd(context, initialDue: todayDay),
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
            SliverList(
              delegate: SliverChildListDelegate([
                for (final id in settings.todayOrder)
                  if (shows(id)) ...?sections[id],
                if (visibleTasks.isEmpty && !(shows('plan') && mine.isNotEmpty))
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

/// Poziv da se isplanira dan; poravnat s ostatkom ekrana.
class _PlanPrompt extends StatelessWidget {
  const _PlanPrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 18, pagePadding, 0),
      child: Material(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: cs.surface.withValues(alpha: 0.7), shape: BoxShape.circle),
                  child: Icon(Icons.wb_twilight_rounded, color: cs.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr('planDay'), style: tt.titleSmall),
                      const SizedBox(height: 2),
                      Text(context.tr('planPrompt'), style: tt.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: cs.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Uređivanje ekrana Danas: šta se vidi i kojim redom.
Future<void> showTodayLayout(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => const _TodayLayoutSheet(),
);

class _TodayLayoutSheet extends StatefulWidget {
  const _TodayLayoutSheet();

  @override
  State<_TodayLayoutSheet> createState() => _TodayLayoutSheetState();
}

class _TodayLayoutSheetState extends State<_TodayLayoutSheet> {
  late final SettingsController _s = context.read<SettingsController>();
  late final List<String> _order = [..._s.todayOrder];
  late final Set<String> _hidden = {..._s.todayHidden};

  static const _icons = {
    'score': Icons.stars_rounded,
    'habits': Icons.local_fire_department_rounded,
    'plan': Icons.wb_sunny_rounded,
    'overdue': Icons.warning_amber_rounded,
    'today': Icons.today_rounded,
    'tomorrow': Icons.wb_twilight_rounded,
    'noDate': Icons.event_busy_outlined,
    'waiting': Icons.hourglass_top_rounded,
  };

  static const _labels = {
    'score': 'secScore',
    'habits': 'habitsToday',
    'plan': 'myDay',
    'overdue': 'overdue',
    'today': 'dueToday',
    'tomorrow': 'tomorrow',
    'noDate': 'noDate',
    'waiting': 'waitingOthers',
  };

  void _save() => _s.setTodayLayout(_order, _hidden);

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 4),
            child: Text(context.tr('customizeToday'), style: tt.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 8),
            child: Text(context.tr('customizeTodayHint'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
          Expanded(
            child: ReorderableListView(
              scrollController: scroll,
              buildDefaultDragHandles: false,
              onReorderItem: (from, to) {
                setState(() => _order.insert(to, _order.removeAt(from)));
                _save();
              },
              children: [
                for (final (i, id) in _order.indexed)
                  ListTile(
                    key: ValueKey(id),
                    contentPadding: const EdgeInsets.only(left: pagePadding, right: 8),
                    leading: Icon(_icons[id], color: _hidden.contains(id) ? cs.outline : cs.primary),
                    title: Text(context.tr(_labels[id]!)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: !_hidden.contains(id),
                          onChanged: (v) {
                            setState(() => v ? _hidden.remove(id) : _hidden.add(id));
                            _save();
                          },
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle_rounded)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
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
          fire(context, () => data.repo.setHabitDone(habit, now, !done, uid: data.uid));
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

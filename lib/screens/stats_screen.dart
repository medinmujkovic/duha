import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../logic/task_logic.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/helpers.dart';
import '../ui/palette.dart';

/// Brojke iz završenih zadataka (koje se računaju lokalno, bez dodatnih podataka).
class Stats {
  Stats(this.done, DateTime now) : today = TaskLogic.dayOf(now) {
    for (final t in done) {
      final d = TaskLogic.dayOf(t.completedAt!);
      perDay[d] = (perDay[d] ?? 0) + 1;
    }
  }

  final List<TaskItem> done;
  final DateTime today;
  final Map<DateTime, int> perDay = {};

  int on(DateTime d) => perDay[d] ?? 0;

  int lastDays(int n) {
    var s = 0;
    for (var i = 0; i < n; i++) {
      s += on(today.subtract(Duration(days: i)));
    }
    return s;
  }

  int previousDays(int n) {
    var s = 0;
    for (var i = n; i < 2 * n; i++) {
      s += on(today.subtract(Duration(days: i)));
    }
    return s;
  }

  /// Uzastopni dani (do danas) s barem jednim završenim zadatkom. Ako danas
  /// još nije ništa urađeno, niz se računa od jučer.
  int get streak {
    var d = on(today) > 0 ? today : today.subtract(const Duration(days: 1));
    var n = 0;
    while (on(d) > 0) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  int get focusMinutes => done.fold(0, (s, t) => s + t.focusMinutes);
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  late final Future<Stats> _stats = _load();

  Future<Stats> _load() async {
    final data = context.read<AppData>();
    // Odmah nakon pokretanja prostori možda još nisu učitani.
    for (var i = 0; i < 30 && (!data.loaded || data.projects.isEmpty); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final from = TaskLogic.dayOf(DateTime.now()).subtract(const Duration(days: 30));
    final all = <TaskItem>[];
    for (final s in data.projects) {
      try {
        final list = await data.repo.doneSince(s.id, from);
        all.addAll(list.where((t) => t.completedAt != null && (s.isInbox || t.completedBy == data.uid)));
      } catch (_) {
        // Prostor koji se ne može pročitati preskačemo.
      }
    }
    return Stats(all, DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final habitRate = data.habits.isEmpty
        ? null
        : data.habits.map((h) => HabitLogic.rate(h, now)).reduce((a, b) => a + b) / data.habits.length;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('stats'))),
      body: FutureBuilder<Stats>(
        future: _stats,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final s = snap.data!;
          final week = s.lastDays(7), prev = s.previousDays(7);
          final diff = week - prev;
          Widget tile(String value, String label, {IconData? icon, Color? color}) => Expanded(
            child: AppCard(
              margin: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (icon != null) Icon(icon, color: color ?? cs.primary),
                  const SizedBox(height: 8),
                  FittedBox(child: Text(value, style: tt.headlineMedium)),
                  const SizedBox(height: 2),
                  Text(label, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                child: Text(
                  diff == 0
                      ? context.tr('statsSame')
                      : context.tr(diff > 0 ? 'statsMore' : 'statsLess', {'n': '${diff.abs()}'}),
                  style: tt.titleMedium,
                ),
              ),
              Row(
                children: [
                  tile('$week', context.tr('statsWeek'), icon: Icons.task_alt_rounded),
                  tile('${s.lastDays(30)}', context.tr('statsMonth'), icon: Icons.calendar_month_rounded),
                ],
              ),
              Row(
                children: [
                  tile(
                    '${s.streak}',
                    context.tr('statsStreak'),
                    icon: Icons.local_fire_department_rounded,
                    color: context.duha.accent,
                  ),
                  tile(formatMinutes(context, s.focusMinutes), context.tr('statsFocus'), icon: Icons.timer_rounded),
                ],
              ),
              if (habitRate != null)
                Row(
                  children: [
                    tile(
                      '${(habitRate * 100).round()}%',
                      context.tr('statsHabits'),
                      icon: Icons.self_improvement_rounded,
                      color: context.duha.success,
                    ),
                  ],
                ),
              AppCard(
                margin: const EdgeInsets.fromLTRB(6, 12, 6, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('statsLast14'), style: tt.titleMedium),
                    const SizedBox(height: 16),
                    SizedBox(height: 180, child: _Bars(stats: s)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.stats});

  final Stats stats;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final days = [for (var i = 13; i >= 0; i--) stats.today.subtract(Duration(days: i))];
    final max = days.map(stats.on).fold(1, (a, b) => a > b ? a : b);
    final hero = context.duha.hero;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final d in days)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (stats.on(d) > 0)
                    Text('${stats.on(d)}', style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: stats.on(d) / max),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => Container(
                      height: 4 + 120 * v,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: stats.on(d) == 0
                            ? null
                            : LinearGradient(colors: hero, begin: Alignment.bottomCenter, end: Alignment.topCenter),
                        color: stats.on(d) == 0 ? cs.surfaceContainer : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    child: Text(
                      DateFormat.E(context.lang).format(d).substring(0, 1).toUpperCase(),
                      style: tt.labelSmall?.copyWith(
                        color: d == stats.today ? cs.primary : cs.onSurfaceVariant,
                        fontWeight: d == stats.today ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

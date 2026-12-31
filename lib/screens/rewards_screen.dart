import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../logic/rewards.dart';
import '../services/app_data.dart';
import '../services/settings_controller.dart';
import '../ui/helpers.dart';
import '../ui/palette.dart';

/// Ikona dostignuća.
IconData achievementIcon(String name) => switch (name) {
  'check' => Icons.task_alt_rounded,
  'ten' => Icons.looks_one_rounded,
  'hundred' => Icons.military_tech_rounded,
  'trophy' => Icons.emoji_events_rounded,
  'flame' => Icons.local_fire_department_rounded,
  'crown' => Icons.workspace_premium_rounded,
  'habit' => Icons.repeat_on_rounded,
  'focus' => Icons.timer_rounded,
  'team' => Icons.diversity_3_rounded,
  'sunrise' => Icons.wb_twilight_rounded,
  _ => Icons.star_rounded,
};

/// Kartica nagrada na ekranu Danas: nivo, bodovi, dnevni cilj i niz.
class ScoreCard extends StatelessWidget {
  const ScoreCard({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final goal = context.watch<SettingsController>().dailyGoal;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();
    final s = data.score;
    final today = s.today(now);
    final streak = Rewards.goalStreak(s.days, goal, now);
    final level = s.level;
    final toNext = Rewards.pointsForLevel(level + 1) - s.points;
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 14, pagePadding, 0),
      child: Material(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RewardsScreen())),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
            child: Row(
              children: [
                _LevelBadge(level: level, progress: Rewards.levelProgress(s.points), size: 54),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.tr(Rewards.titleKey(level))}, ${context.tr('points', {'n': '${s.points}'})}',
                        style: tt.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr('toNextLevel', {'n': '$toNext'}),
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (today / goal).clamp(0, 1).toDouble(),
                          minHeight: 8,
                          color: today >= goal ? context.duha.success : cs.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr('dailyGoalProgress', {'done': '$today', 'goal': '$goal'}),
                        style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      color: streak > 0 ? const Color(0xFFF76B15) : cs.outlineVariant,
                      size: 28,
                    ),
                    Text('$streak', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({required this.level, required this.progress, this.size = 64});

  final int level;
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: progress,
            strokeWidth: size / 11,
            backgroundColor: cs.surfaceContainerHighest,
            strokeCap: StrokeCap.round,
          ),
          Center(
            child: Text(
              '$level',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontSize: size * 0.38, fontWeight: FontWeight.w800, color: cs.primary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uspjesi: nivo, bodovi, dnevni cilj, niz i dostignuća.
class RewardsScreen extends StatelessWidget {
  const RewardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final settings = context.watch<SettingsController>();
    final goal = settings.dailyGoal;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();
    final s = data.score;
    final bestHabit = data.habits.fold<int>(0, (m, h) {
      final b = HabitLogic.bestStreak(h, now);
      return b > m ? b : m;
    });
    final list = Rewards.achievements(
      s,
      goal: goal,
      bestHabitStreak: bestHabit,
      sharedProjects: data.sharedProjects.length,
    );
    final unlocked = list.where((a) => a.unlocked).length;
    final level = s.level;

    Widget stat(IconData icon, String value, String label, Color color) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 6),
            Text(value, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            Text(label, textAlign: TextAlign.center, maxLines: 2, style: tt.bodySmall),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('rewards'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const SizedBox(height: 8),
          Center(
            child: _LevelBadge(level: level, progress: Rewards.levelProgress(s.points), size: 110),
          ),
          const SizedBox(height: 12),
          Center(child: Text(context.tr(Rewards.titleKey(level)), style: tt.headlineSmall)),
          Center(
            child: Text(
              context.tr('toNextLevel', {'n': '${Rewards.pointsForLevel(level + 1) - s.points}'}),
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding - 4),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  stat(Icons.stars_rounded, '${s.points}', context.tr('pointsLabel'), cs.primary),
                  stat(Icons.task_alt_rounded, '${s.done}', context.tr('tasksDone'), context.duha.success),
                  stat(
                    Icons.local_fire_department_rounded,
                    '${Rewards.goalStreak(s.days, goal, now)}',
                    context.tr('goalStreak'),
                    const Color(0xFFF76B15),
                  ),
                ],
              ),
            ),
          ),
          SectionHeader(context.tr('dailyGoal')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: Row(
              children: [
                Expanded(child: Text(context.tr('dailyGoalHint', {'n': '$goal'}), style: tt.bodyMedium)),
                IconButton.filledTonal(
                  onPressed: goal > 1 ? () => settings.setDailyGoal(goal - 1) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 40,
                  child: Text('$goal', textAlign: TextAlign.center, style: tt.titleLarge),
                ),
                IconButton.filledTonal(
                  onPressed: goal < 30 ? () => settings.setDailyGoal(goal + 1) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
          SectionHeader(context.tr('last12Weeks')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: _ActivityGrid(days: s.days, goal: goal, now: now),
          ),
          SectionHeader(context.tr('achievements'), trailing: Text('$unlocked / ${list.length}', style: tt.labelLarge)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding - 4),
            child: LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth > 600 ? 4 : 2;
                return Wrap(
                  children: [
                    for (final a in list)
                      SizedBox(
                        width: box.maxWidth / cols,
                        child: _AchievementTile(a: a),
                      ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 18, pagePadding, 0),
            child: Text(context.tr('pointsHow'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.a});

  final Achievement a;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final on = a.unlocked;
    const gold = Color(0xFFE0A100);
    return Container(
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: on ? gold.withValues(alpha: 0.12) : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: on ? gold.withValues(alpha: 0.5) : cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(achievementIcon(a.icon), size: 30, color: on ? gold : cs.outline),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(a.key), style: tt.labelLarge),
                const SizedBox(height: 2),
                Text(
                  context.tr('${a.key}Hint'),
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  maxLines: 2,
                ),
                if (!on) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: a.progress, minHeight: 5),
                  ),
                  const SizedBox(height: 2),
                  Text('${a.value} / ${a.target}', style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dvanaest sedmica: svaki kvadratić je dan, jača boja znači više urađenog.
class _ActivityGrid extends StatelessWidget {
  const _ActivityGrid({required this.days, required this.goal, required this.now});

  final Map<String, int> days;
  final int goal;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: today.weekday - 1 + 7 * 11));
    return LayoutBuilder(
      builder: (context, box) {
        final cell = (box.maxWidth - 11 * 4) / 12;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var w = 0; w < 12; w++)
              Padding(
                padding: EdgeInsets.only(right: w == 11 ? 0 : 4),
                child: Column(
                  children: [
                    for (var d = 0; d < 7; d++)
                      () {
                        final day = DateTime(start.year, start.month, start.day + w * 7 + d);
                        final n = days[Rewards.dayKey(day)] ?? 0;
                        final future = day.isAfter(today);
                        final t = (n / goal).clamp(0, 1).toDouble();
                        return Container(
                          width: cell,
                          height: (cell * 0.62).clamp(8, 22).toDouble(),
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            color: future
                                ? Colors.transparent
                                : (n == 0
                                      ? cs.surfaceContainerHighest
                                      : Color.lerp(cs.primaryContainer, cs.primary, t)),
                            borderRadius: BorderRadius.circular(4),
                            border: day == today ? Border.all(color: cs.primary, width: 1.5) : null,
                          ),
                        );
                      }(),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

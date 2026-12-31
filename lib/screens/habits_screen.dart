import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../models/habit.dart';
import '../services/app_data.dart';
import '../ui/check_button.dart';
import '../ui/confetti.dart';
import '../ui/habit_widgets.dart';
import '../ui/helpers.dart';
import 'home_shell.dart';

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final now = DateTime.now();
    final habits = data.habits;
    final today = habits.where((h) => HabitLogic.isScheduled(h, now)).toList();
    final other = habits.where((h) => !HabitLogic.isScheduled(h, now)).toList();
    return Scaffold(
      appBar: pageBar(
        context,
        context.tr('habits'),
        actions: [const SearchButton(), if (MediaQuery.sizeOf(context).width < 640) const ProfileButton()],
      ),
      body: habits.isEmpty
          ? EmptyState(icon: Icons.local_fire_department_rounded, text: context.tr('habitsEmpty'))
          : ListView(
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                IntroText(context.tr('habitsIntro')),
                if (today.isNotEmpty) SectionHeader(context.tr('today'), count: today.length),
                for (final (i, h) in today.indexed) _HabitCard(habit: h, now: now, index: i),
                if (other.isNotEmpty) SectionHeader(context.tr('notScheduledToday'), count: other.length),
                for (final (i, h) in other.indexed) _HabitCard(habit: h, now: now, index: i + today.length),
              ],
            ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({required this.habit, required this.now, required this.index});

  final Habit habit;
  final DateTime now;
  final int index;

  void _toggle(BuildContext context, DateTime day) {
    final data = context.read<AppData>();
    final done = HabitLogic.isDone(habit, day);
    fire(context, () => data.repo.setHabitDone(habit, day, !done));
    final streak = HabitLogic.currentStreak(habit, now);
    if (!done && HabitLogic.dayOf(day) == HabitLogic.dayOf(now) && (streak + 1) % 7 == 0) {
      celebrate(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final color = Color(habit.colorValue);
    final streak = HabitLogic.currentStreak(habit, now);
    final scheduled = HabitLogic.isScheduled(habit, now);
    return AppCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: habit.id))),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(habit.emoji, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(habit.name, style: tt.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      streak > 0
                          ? '🔥 ${context.tr('streak', {'n': '$streak'})}'
                          : (habit.daily ? context.tr('everyDay') : weekdaysLabel(context, habit.days)),
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (scheduled)
                CheckButton(
                  checked: HabitLogic.isDone(habit, now),
                  color: color,
                  size: 32,
                  onTap: () => _toggle(context, now),
                  semanticLabel: habit.name,
                ),
            ],
          ),
          const SizedBox(height: 10),
          WeekDots(
            habit: habit,
            now: now,
            onTapDay: (d) {
              if (HabitLogic.isScheduled(habit, d)) _toggle(context, d);
            },
          ),
        ],
      ),
    );
  }
}

class HabitDetailScreen extends StatelessWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final String habitId;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    Habit? habit;
    for (final h in data.habits) {
      if (h.id == habitId) habit = h;
    }
    if (habit == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(icon: Icons.search_off_rounded, text: context.tr('notFound')),
      );
    }
    final h = habit;
    final now = DateTime.now();
    final tt = Theme.of(context).textTheme;
    final color = Color(h.colorValue);
    Widget stat(String label, String value) => Expanded(
      child: AppCard(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: tt.headlineSmall?.copyWith(color: color)),
            const SizedBox(height: 2),
            Text(label, style: tt.bodySmall),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text('${h.emoji}  ${h.name}'),
        actions: [
          IconButton(
            tooltip: context.tr('edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showHabitEditor(context, habit: h),
          ),
          IconButton(
            tooltip: context.tr('delete'),
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              final ok = await confirm(
                context,
                context.tr('deleteHabitConfirm', {'name': h.name}),
                okLabel: context.tr('delete'),
                danger: true,
              );
              if (!ok || !context.mounted) return;
              Navigator.pop(context);
              fire(context, () => data.repo.deleteHabit(h));
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
        children: [
          Row(
            children: [
              stat(context.tr('currentStreak'), '${HabitLogic.currentStreak(h, now)}'),
              stat(context.tr('bestStreak'), '${HabitLogic.bestStreak(h, now)}'),
              stat(context.tr('successRate'), '${(HabitLogic.rate(h, now) * 100).round()}%'),
            ],
          ),
          const SizedBox(height: 8),
          AppCard(
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('last20Weeks'), style: tt.titleSmall),
                const SizedBox(height: 12),
                HabitHeatmap(habit: h, now: now),
              ],
            ),
          ),
          AppCard(
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.notifications_none_rounded),
                const SizedBox(width: 12),
                Expanded(child: Text(h.reminder ?? context.tr('noReminder'))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _emojis = ['✅', '💧', '📚', '🏃', '🧘', '💪', '🥗', '😴', '✍️', '🎯', '🧠', '🌿', '🚭', '💊', '🎸', '🧹'];

/// Pravljenje i uređivanje navike.
Future<void> showHabitEditor(BuildContext context, {Habit? habit}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: _HabitEditor(habit: habit),
  ),
);

class _HabitEditor extends StatefulWidget {
  const _HabitEditor({this.habit});

  final Habit? habit;

  @override
  State<_HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<_HabitEditor> {
  late final TextEditingController _name = TextEditingController(text: widget.habit?.name ?? '');
  late String _emoji = widget.habit?.emoji ?? '✅';
  late int _color = widget.habit?.colorValue ?? appPalette.first.toARGB32();
  late final List<int> _days = [
    ...(widget.habit?.days ?? const [1, 2, 3, 4, 5, 6, 7]),
  ];
  late String? _reminder = widget.habit?.reminder;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty || _days.isEmpty) return;
    final data = context.read<AppData>();
    final projectId = widget.habit?.projectId ?? data.inbox?.id;
    if (projectId == null) return;
    final base = widget.habit ?? Habit(id: '', projectId: projectId, name: name);
    final h = base.copyWith(
      name: name,
      emoji: _emoji,
      colorValue: _color,
      days: (_days..sort()),
      reminder: _reminder,
      clearReminder: _reminder == null,
    );
    fire(context, () => data.repo.saveHabit(h));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(widget.habit == null ? 'newHabit' : 'editHabit'), style: tt.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: widget.habit == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: context.tr('habitName')),
          ),
          const SizedBox(height: 16),
          Text(context.tr('icon'), style: tt.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in _emojis)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _emoji = e),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: e == _emoji ? cs.primaryContainer : cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 20)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(context.tr('color'), style: tt.labelLarge),
          const SizedBox(height: 8),
          ColorChoice(value: _color, onChanged: (v) => setState(() => _color = v)),
          const SizedBox(height: 16),
          Text(context.tr('habitDays'), style: tt.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(context.tr(weekdayKeys[d - 1])),
                  selected: _days.contains(d),
                  showCheckmark: false,
                  onSelected: (s) => setState(() => s ? _days.add(d) : _days.remove(d)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_none_rounded),
            title: Text(context.tr('reminder')),
            subtitle: Text(_reminder ?? context.tr('noReminder')),
            trailing: _reminder == null
                ? null
                : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _reminder = null)),
            onTap: () async {
              final parts = (_reminder ?? '08:00').split(':');
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
              );
              if (t != null) {
                setState(
                  () => _reminder = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
                );
              }
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _save, child: Text(context.tr('save'))),
          ),
        ],
      ),
    );
  }
}

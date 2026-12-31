import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/habit_logic.dart';
import '../logic/task_logic.dart';
import '../models/project.dart';
import '../models/sprint.dart';
import '../services/app_data.dart';
import '../ui/confetti.dart';
import '../ui/helpers.dart';
import 'home_shell.dart';
import 'project_screen.dart';

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final goals = data.allGoals;
    final active = goals.where((g) => !g.achieved).toList();
    final achieved = goals.where((g) => g.achieved).toList();
    return Scaffold(
      appBar: pageBar(
        context,
        context.tr('goals'),
        icon: Icons.flag_rounded,
        actions: [const SearchButton(), if (MediaQuery.sizeOf(context).width < 640) const ProfileButton()],
      ),
      body: goals.isEmpty
          ? EmptyState(icon: Icons.flag_rounded, text: context.tr('goalsEmpty'))
          : ListView(
              padding: const EdgeInsets.only(bottom: 120, top: 4),
              children: [
                IntroText(context.tr('goalsIntro')),
                for (final (i, g) in active.indexed) _GoalCard(goal: g, index: i),
                if (achieved.isNotEmpty) SectionHeader(context.tr('achieved'), count: achieved.length),
                for (final (i, g) in achieved.indexed) _GoalCard(goal: g, index: i + active.length),
              ],
            ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal, required this.index});

  final Goal goal;
  final int index;

  @override
  Widget build(BuildContext context) {
    final data = context.read<AppData>();
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final color = Color(goal.colorValue);
    final p = data.goalProgress(goal);
    final space = data.projectById(goal.projectId);
    final target = goal.targetDate;
    String? when;
    if (target != null) {
      final days = TaskLogic.dayOf(target).difference(TaskLogic.dayOf(DateTime.now())).inDays;
      when = days < 0 ? context.tr('overdueGoal') : context.tr('daysToGo', {'n': '$days'});
    }
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GoalDetailScreen(projectId: goal.projectId, goalId: goal.id),
        ),
      ),
      child: Row(
        children: [
          ProgressRing(
            value: p,
            size: 62,
            stroke: 7,
            color: color,
            child: goal.achieved
                ? Icon(Icons.emoji_events_rounded, color: color)
                : Text('${(p * 100).round()}%', style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(goal.title, style: tt.titleMedium),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  children: [
                    if (space != null && !space.isInbox) Text(space.name, style: tt.bodySmall?.copyWith(color: color)),
                    if (when != null) Text(when, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    if (goal.milestones.isNotEmpty)
                      Text(
                        '${context.tr('milestones')} ${goal.milestones.where((m) => m.done).length}/${goal.milestones.length}',
                        style: tt.bodySmall,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

class GoalDetailScreen extends StatelessWidget {
  const GoalDetailScreen({super.key, required this.projectId, required this.goalId});

  final String projectId;
  final String goalId;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    Goal? goal;
    for (final g in data.goalsIn(projectId)) {
      if (g.id == goalId) goal = g;
    }
    if (goal == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(icon: Icons.search_off_rounded, text: context.tr('notFound')),
      );
    }
    final g = goal;
    final tt = Theme.of(context).textTheme;
    final color = Color(g.colorValue);
    final p = data.goalProgress(g);
    final projects = {for (final p in data.projects) p.id: p};
    final habits = {for (final h in data.habits) h.id: h};
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: Text(g.title),
        actions: [
          IconButton(
            tooltip: context.tr('edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => openGoalEditor(context, goal: g),
          ),
          IconButton(
            tooltip: context.tr('delete'),
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              final ok = await confirm(
                context,
                context.tr('deleteConfirm', {'title': g.title}),
                okLabel: context.tr('delete'),
                danger: true,
              );
              if (!ok || !context.mounted) return;
              Navigator.pop(context);
              fire(context, () => data.repo.deleteGoal(g));
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: ProgressRing(
                value: p,
                size: 150,
                stroke: 12,
                color: color,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${(p * 100).round()}%', style: tt.displaySmall),
                    if (g.targetDate != null) Text(formatDate(context, g.targetDate!), style: tt.bodySmall),
                  ],
                ),
              ),
            ),
          ),
          if (g.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(g.description, style: tt.bodyLarge, textAlign: TextAlign.center),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(context.tr('goalProgressHint'), style: tt.bodySmall, textAlign: TextAlign.center),
          ),
          if (g.milestones.isEmpty && g.projectIds.isEmpty && g.habitIds.isEmpty)
            AppCard(
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded, color: color),
                  const SizedBox(width: 12),
                  Expanded(child: Text(context.tr('goalNothingLinked'), style: tt.bodyMedium)),
                ],
              ),
            ),
          if (g.milestones.isNotEmpty) ...[
            SectionHeader(context.tr('milestones'), count: g.milestones.length),
            for (var i = 0; i < g.milestones.length; i++)
              CheckboxListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                value: g.milestones[i].done,
                title: Text(
                  g.milestones[i].text,
                  style: TextStyle(decoration: g.milestones[i].done ? TextDecoration.lineThrough : null),
                ),
                onChanged: (v) {
                  final items = [...g.milestones];
                  items[i] = Milestone(text: items[i].text, done: v ?? false);
                  fire(context, () => data.repo.setMilestones(g, items));
                  if (items.every((m) => m.done)) celebrate(context);
                },
              ),
          ],
          if (g.projectIds.isNotEmpty) ...[
            SectionHeader(context.tr('linkedProjects')),
            for (final id in g.projectIds)
              if (projects[id] != null)
                AppCard(
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectScreen(projectId: id))),
                  child: Row(
                    children: [
                      ProgressRing(
                        value: projects[id]!.progress,
                        size: 36,
                        stroke: 4,
                        color: Color(projects[id]!.colorValue),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(projects[id]!.name, style: tt.titleSmall)),
                      Text('${(projects[id]!.progress * 100).round()}%'),
                    ],
                  ),
                ),
          ],
          if (g.habitIds.isNotEmpty) ...[
            SectionHeader(context.tr('linkedHabits')),
            for (final id in g.habitIds)
              if (habits[id] != null)
                AppCard(
                  child: Row(
                    children: [
                      Text(habits[id]!.emoji, style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(habits[id]!.name, style: tt.titleSmall)),
                      Text('${(HabitLogic.rate(habits[id]!, now) * 100).round()}%'),
                    ],
                  ),
                ),
          ],
          Padding(
            padding: const EdgeInsets.all(20),
            child: g.achieved
                ? OutlinedButton.icon(
                    onPressed: () => fire(context, () => data.repo.setGoalAchieved(g, false)),
                    icon: const Icon(Icons.undo_rounded),
                    label: Text(context.tr('reopen')),
                  )
                : FilledButton.icon(
                    onPressed: () async {
                      // Ručno označavanje preskače izračunati napredak, pa pitamo.
                      if (p < 1 &&
                          !await confirm(
                            context,
                            context.tr('confirmAchieved', {'p': '${(p * 100).round()}'}),
                            okLabel: context.tr('markAchieved'),
                          )) {
                        return;
                      }
                      if (!context.mounted) return;
                      fire(context, () => data.repo.setGoalAchieved(g, true));
                      celebrate(context);
                    },
                    icon: const Icon(Icons.emoji_events_rounded),
                    label: Text(context.tr('markAchieved')),
                  ),
          ),
        ],
      ),
    );
  }
}

void openGoalEditor(BuildContext context, {Goal? goal}) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => GoalEditorScreen(goal: goal)));

class GoalEditorScreen extends StatefulWidget {
  const GoalEditorScreen({super.key, this.goal});

  final Goal? goal;

  @override
  State<GoalEditorScreen> createState() => _GoalEditorScreenState();
}

class _GoalEditorScreenState extends State<GoalEditorScreen> {
  late final TextEditingController _title = TextEditingController(text: widget.goal?.title ?? '');
  late final TextEditingController _desc = TextEditingController(text: widget.goal?.description ?? '');
  late String? _spaceId = widget.goal?.projectId ?? context.read<AppData>().inbox?.id;
  late DateTime? _target = widget.goal?.targetDate;
  late int _color = widget.goal?.colorValue ?? appPalette[3].toARGB32();
  late List<Milestone> _milestones = [...(widget.goal?.milestones ?? const [])];
  late Set<String> _projects = {...(widget.goal?.projectIds ?? const [])};
  late Set<String> _habits = {...(widget.goal?.habitIds ?? const [])};

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    final data = context.read<AppData>();
    if (title.isEmpty || _spaceId == null) return;
    final space = data.projectById(_spaceId!);
    final g = Goal(
      id: widget.goal?.id ?? '',
      projectId: _spaceId!,
      title: title,
      description: _desc.text.trim(),
      targetDate: _target,
      projectIds: _projects.where((id) => data.projectById(id) != null).toList(),
      habitIds: (space?.isInbox ?? false) ? _habits.toList() : const [],
      milestones: _milestones,
      colorValue: _color,
      achieved: widget.goal?.achieved ?? false,
      createdBy: widget.goal?.createdBy ?? data.uid,
    );
    fire(context, () => data.repo.saveGoal(g));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final tt = Theme.of(context).textTheme;
    final Project? space = _spaceId == null ? null : data.projectById(_spaceId!);
    final projects = data.realProjects;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(widget.goal == null ? 'newGoal' : 'editGoal')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: Text(context.tr('save'))),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          TextField(
            controller: _title,
            autofocus: widget.goal == null,
            textCapitalization: TextCapitalization.sentences,
            style: tt.titleMedium,
            decoration: InputDecoration(labelText: context.tr('goalTitle')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _desc,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: context.tr('description')),
          ),
          if (widget.goal == null) ...[
            SectionHeader(context.tr('space')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in data.projects)
                  ChoiceChip(
                    avatar: s.emoji.isEmpty ? null : Text(s.emoji),
                    label: Text(projectName(context, s)),
                    selected: _spaceId == s.id,
                    onSelected: (_) => setState(() {
                      _spaceId = s.id;
                      _projects = {};
                      _habits = {};
                    }),
                  ),
              ],
            ),
          ],
          SectionHeader(context.tr('targetDate')),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                avatar: const Icon(Icons.event_rounded, size: 18),
                label: Text(_target == null ? context.tr('noTargetDate') : formatDate(context, _target!)),
                onPressed: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _target ?? DateTime(now.year, now.month + 3, now.day),
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 20),
                  );
                  if (d != null) setState(() => _target = d);
                },
              ),
              if (_target != null)
                IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _target = null)),
            ],
          ),
          SectionHeader(context.tr('color')),
          ColorChoice(value: _color, onChanged: (v) => setState(() => _color = v)),
          SectionHeader(
            context.tr('milestones'),
            trailing: IconButton(
              icon: const Icon(Icons.add_rounded),
              onPressed: () async {
                final t = await promptText(context, title: context.tr('addMilestone'), label: context.tr('title'));
                if (t != null && t.isNotEmpty) setState(() => _milestones = [..._milestones, Milestone(text: t)]);
              },
            ),
          ),
          for (var i = 0; i < _milestones.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_milestones[i].done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded),
              title: Text(_milestones[i].text),
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => setState(() => _milestones = [..._milestones]..removeAt(i)),
              ),
            ),
          if (projects.isNotEmpty) ...[
            SectionHeader(context.tr('linkedProjects')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in projects)
                  FilterChip(
                    avatar: CircleAvatar(backgroundColor: Color(p.colorValue), radius: 5),
                    label: Text(p.name),
                    selected: _projects.contains(p.id),
                    onSelected: (s) => setState(() => s ? _projects.add(p.id) : _projects.remove(p.id)),
                  ),
              ],
            ),
          ],
          if ((space?.isInbox ?? false) && data.habits.isNotEmpty) ...[
            SectionHeader(context.tr('linkedHabits')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final h in data.habits)
                  FilterChip(
                    label: Text('${h.emoji} ${h.name}'),
                    selected: _habits.contains(h.id),
                    onSelected: (s) => setState(() => s ? _habits.add(h.id) : _habits.remove(h.id)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

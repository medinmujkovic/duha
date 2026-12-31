import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/sprint_logic.dart';
import '../models/project.dart';
import '../models/sprint.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/burndown_chart.dart';
import '../ui/helpers.dart';
import '../ui/kanban_board.dart';
import '../ui/quick_add.dart';
import '../ui/project_task_list.dart';

String sprintStatusLabel(BuildContext context, SprintStatus s) => context.tr(switch (s) {
  SprintStatus.planned => 'sprintPlanned',
  SprintStatus.active => 'sprintActive',
  SprintStatus.done => 'sprintDone',
});

/// Lista sprintova jednog prostora.
class SprintsTab extends StatefulWidget {
  const SprintsTab({super.key, required this.project});

  final Project project;

  @override
  State<SprintsTab> createState() => _SprintsTabState();
}

class _SprintsTabState extends State<SprintsTab> {
  late final Stream<List<Sprint>> _stream = context.read<AppData>().repo.streamSprints(widget.project.id);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Sprint>>(
      stream: _stream,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final sprints = snap.data!;
        final newBtn = FilledButton.icon(
          onPressed: () => showSprintEditor(context, widget.project, count: sprints.length),
          icon: const Icon(Icons.add_rounded),
          label: Text(context.tr('newSprint')),
        );
        if (sprints.isEmpty) {
          return EmptyState(icon: Icons.directions_run_rounded, text: context.tr('sprintsEmpty'), action: newBtn);
        }
        final tt = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        final now = DateTime.now();
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 120),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(alignment: Alignment.centerLeft, child: newBtn),
            ),
            for (final s in sprints)
              AppCard(
                color: s.status == SprintStatus.active ? cs.primaryContainer.withValues(alpha: 0.5) : null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SprintScreen(projectId: widget.project.id, sprintId: s.id),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      s.status == SprintStatus.done
                          ? Icons.check_circle_rounded
                          : (s.status == SprintStatus.active ? Icons.play_circle_rounded : Icons.schedule_rounded),
                      color: s.status == SprintStatus.active ? cs.primary : cs.onSurfaceVariant,
                      size: 32,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name, style: tt.titleMedium),
                          Text('${formatDate(context, s.start)} → ${formatDate(context, s.end)}', style: tt.bodySmall),
                          if (s.goal.isNotEmpty) Text(s.goal, style: tt.bodySmall),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(sprintStatusLabel(context, s.status), style: tt.labelMedium),
                        if (s.status == SprintStatus.active)
                          Text(context.tr('daysLeft', {'n': '${SprintLogic.daysLeft(s, now)}'}), style: tt.bodySmall),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class SprintScreen extends StatefulWidget {
  const SprintScreen({super.key, required this.projectId, required this.sprintId});

  final String projectId;
  final String sprintId;

  @override
  State<SprintScreen> createState() => _SprintScreenState();
}

class _SprintScreenState extends State<SprintScreen> {
  late final _repo = context.read<AppData>().repo;
  late final Stream<List<Sprint>> _sprints = _repo.streamSprints(widget.projectId);
  late final Stream<List<TaskItem>> _tasks = _repo.streamSprintTasks(widget.projectId, widget.sprintId);
  bool _board = false;

  Future<void> _addFromBacklog(Project space) async {
    final data = context.read<AppData>();
    final backlog = data.openIn(space.id).where((t) => t.sprintId == null).toList();
    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(ctx.tr('addFromBacklog')),
          content: SizedBox(
            width: 420,
            child: backlog.isEmpty
                ? Text(ctx.tr('emptyList'))
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in backlog)
                        CheckboxListTile(
                          value: selected.contains(t.id),
                          title: Text(t.title),
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: (v) => setState(() => v == true ? selected.add(t.id) : selected.remove(t.id)),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('save'))),
          ],
        ),
      ),
    );
    if (ok == true && selected.isNotEmpty && mounted) {
      fire(context, () => _repo.setSprint(space.id, selected, widget.sprintId));
    }
  }

  Future<void> _close(Sprint s, List<Sprint> all, List<TaskItem> tasks) async {
    final unfinished = tasks.where((t) => !t.isDone).toList();
    final next = all.where((x) => x.status == SprintStatus.planned && x.id != s.id).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    String? target;
    if (unfinished.isNotEmpty) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  ctx.tr('closeSprintTitle', {'n': '${unfinished.length}'}),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(ctx.tr('moveToBacklog')),
                onTap: () => Navigator.pop(ctx, ''),
              ),
              for (final n in next)
                ListTile(
                  leading: const Icon(Icons.arrow_forward_rounded),
                  title: Text(ctx.tr('moveTo', {'name': n.name})),
                  onTap: () => Navigator.pop(ctx, n.id),
                ),
            ],
          ),
        ),
      );
      if (choice == null) return;
      target = choice.isEmpty ? null : choice;
    }
    if (!mounted) return;
    fire(context, () => _repo.closeSprint(s, unfinished, moveTo: target));
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final space = data.projectById(widget.projectId);
    return StreamBuilder<List<Sprint>>(
      stream: _sprints,
      builder: (context, ss) {
        final all = ss.data ?? const <Sprint>[];
        Sprint? sprint;
        for (final s in all) {
          if (s.id == widget.sprintId) sprint = s;
        }
        if (space == null || (ss.hasData && sprint == null)) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(icon: Icons.search_off_rounded, text: context.tr('notFound')),
          );
        }
        if (sprint == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final s = sprint;
        return StreamBuilder<List<TaskItem>>(
          stream: _tasks,
          builder: (context, ts) {
            final tasks = ts.data ?? const <TaskItem>[];
            final open = tasks.where((t) => !t.isDone).toList();
            final done = tasks.where((t) => t.isDone).toList();
            final now = DateTime.now();
            final tt = Theme.of(context).textTheme;
            final progress = SprintLogic.progress(tasks);
            final header = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ProgressRing(
                            value: progress,
                            size: 56,
                            child: Text(
                              '${(progress * 100).round()}%',
                              style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(sprintStatusLabel(context, s.status), style: tt.labelLarge),
                                Text(
                                  '${formatDate(context, s.start)} → ${formatDate(context, s.end)}',
                                  style: tt.bodySmall,
                                ),
                                if (s.status == SprintStatus.active)
                                  Text(
                                    context.tr('daysLeft', {'n': '${SprintLogic.daysLeft(s, now)}'}),
                                    style: tt.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          Text('${done.length}/${tasks.length}', style: tt.titleLarge),
                        ],
                      ),
                      if (s.goal.isNotEmpty) ...[const SizedBox(height: 12), Text(s.goal, style: tt.bodyMedium)],
                    ],
                  ),
                ),
                if (tasks.isNotEmpty)
                  AppCard(
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr('burndown'), style: tt.titleSmall),
                        const SizedBox(height: 12),
                        BurndownChart(
                          ideal: SprintLogic.ideal(s, tasks.length),
                          actual: SprintLogic.actual(s, tasks, now),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: false, icon: Icon(Icons.view_agenda_outlined, size: 18)),
                          ButtonSegment(value: true, icon: Icon(Icons.view_kanban_outlined, size: 18)),
                        ],
                        selected: {_board},
                        onSelectionChanged: (v) => setState(() => _board = v.first),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _addFromBacklog(space),
                        icon: const Icon(Icons.playlist_add_rounded),
                        label: Text(context.tr('addFromBacklog')),
                      ),
                    ],
                  ),
                ),
              ],
            );
            return Scaffold(
              appBar: AppBar(
                title: Text(s.name),
                actions: [
                  if (s.status == SprintStatus.planned)
                    TextButton.icon(
                      onPressed: () {
                        // Samo jedan aktivan sprint u prostoru.
                        if (all.any((x) => x.status == SprintStatus.active)) {
                          showSnack(context, context.tr('oneActiveSprint'));
                          return;
                        }
                        fire(context, () => _repo.setSprintStatus(s, SprintStatus.active));
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(context.tr('startSprint')),
                    ),
                  if (s.status == SprintStatus.active)
                    TextButton.icon(
                      onPressed: () => _close(s, all, tasks),
                      icon: const Icon(Icons.flag_rounded),
                      label: Text(context.tr('closeSprint')),
                    ),
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        showSprintEditor(context, space, sprint: s);
                      } else {
                        final ok = await confirm(
                          context,
                          context.tr('deleteSprintConfirm', {'name': s.name}),
                          okLabel: context.tr('delete'),
                          danger: true,
                        );
                        if (!ok || !context.mounted) return;
                        Navigator.pop(context);
                        fire(context, () => _repo.deleteSprint(s, tasks));
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(value: 'edit', child: Text(ctx.tr('edit'))),
                      PopupMenuItem(value: 'delete', child: Text(ctx.tr('delete'))),
                    ],
                  ),
                ],
              ),
              floatingActionButton: AddFab(
                heroTag: 'fab-sprint',
                tooltip: context.tr('newTask'),
                onPressed: () => showQuickAdd(context, projectId: space.id, sprintId: s.id),
              ),
              body: _board
                  ? Column(
                      children: [
                        header,
                        Expanded(
                          child: KanbanBoard(project: space, open: open),
                        ),
                      ],
                    )
                  : ProjectTaskList(project: space, open: open, done: done, grouping: TaskGrouping.due, header: header),
            );
          },
        );
      },
    );
  }
}

/// Pravljenje i uređivanje sprinta.
Future<void> showSprintEditor(BuildContext context, Project space, {Sprint? sprint, int count = 0}) async {
  final data = context.read<AppData>();
  final name = TextEditingController(text: sprint?.name ?? 'Sprint ${count + 1}');
  final goal = TextEditingController(text: sprint?.goal ?? '');
  final today = DateTime.now();
  var start = sprint?.start ?? DateTime(today.year, today.month, today.day);
  var end = sprint?.end ?? start.add(const Duration(days: 13));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(ctx.tr(sprint == null ? 'newSprint' : 'editSprint')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(labelText: ctx.tr('sprintName')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: goal,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: ctx.tr('sprintGoal')),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate: start,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (d != null) {
                          setState(() {
                            start = d;
                            if (!end.isAfter(start)) end = start.add(const Duration(days: 13));
                          });
                        }
                      },
                      child: Text('${ctx.tr('start')}: ${formatDate(ctx, start)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate: end,
                          firstDate: start,
                          lastDate: DateTime(2100),
                        );
                        if (d != null) setState(() => end = d);
                      },
                      child: Text('${ctx.tr('end')}: ${formatDate(ctx, end)}'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('save'))),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty || !context.mounted) return;
  final s = Sprint(
    id: sprint?.id ?? '',
    projectId: space.id,
    name: name.text.trim(),
    goal: goal.text.trim(),
    start: start,
    end: end,
    status: sprint?.status ?? SprintStatus.planned,
    createdBy: sprint?.createdBy ?? data.uid,
  );
  fire(context, () => data.repo.saveSprint(s));
}

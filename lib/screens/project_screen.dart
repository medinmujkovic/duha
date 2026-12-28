import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/chat_view.dart';
import '../ui/helpers.dart';
import '../ui/kanban_board.dart';
import '../ui/quick_add.dart';
import '../ui/task_tile.dart';
import 'projects_screen.dart';
import 'templates_screen.dart';

class ProjectScreen extends StatefulWidget {
  const ProjectScreen({super.key, required this.spaceId, required this.projectId});

  final String spaceId;
  final String projectId;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> {
  late final Stream<List<TaskItem>> _tasks =
      context.read<AppData>().repo.streamProjectTasks(widget.spaceId, widget.projectId);
  bool _board = false;
  bool _showDone = true;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final space = data.spaceById(widget.spaceId);
    final project = data.projectById(widget.spaceId, widget.projectId);
    if (space == null || project == null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.search_off_rounded, text: context.tr('notFound')));
    }
    final tt = Theme.of(context).textTheme;
    final color = Color(project.colorValue);
    final canEdit = space.isPersonal || project.createdBy == data.uid || space.canManage(data.uid);

    final tasksView = StreamBuilder<List<TaskItem>>(
      stream: _tasks,
      builder: (context, snap) {
        final all = snap.data ?? const <TaskItem>[];
        final open = all.where((t) => !t.isDone).toList();
        final done = all.where((t) => t.isDone).toList()
          ..sort((a, b) => (b.completedAt ?? DateTime(0)).compareTo(a.completedAt ?? DateTime(0)));
        final header = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppCard(
            color: color.withValues(alpha: 0.08),
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(children: [
              ProgressRing(
                value: project.progress,
                size: 60,
                color: color,
                child: Text('${(project.progress * 100).round()}%',
                    style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(space.name, style: tt.labelMedium?.copyWith(color: color)),
                  Text(context.tr('tasksCount', {'done': '${project.doneCount}', 'total': '${project.taskCount}'}),
                      style: tt.titleMedium),
                  if (project.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(project.description, style: tt.bodySmall),
                  ],
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Wrap(spacing: 8, children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.view_agenda_outlined, size: 18)),
                  ButtonSegment(value: true, icon: Icon(Icons.view_kanban_outlined, size: 18)),
                ],
                selected: {_board},
                onSelectionChanged: (v) => setState(() => _board = v.first),
              ),
              FilterChip(
                label: Text(context.tr('showDone')),
                selected: _showDone,
                onSelected: (v) => setState(() => _showDone = v),
              ),
            ]),
          ),
        ]);
        if (_board) {
          return Column(children: [
            header,
            Expanded(child: KanbanBoard(space: space, open: open, done: done)),
          ]);
        }
        return TaskSections(
          space: space,
          open: open,
          done: _showDone ? done : const [],
          showProject: false,
          header: header,
        );
      },
    );

    final isGroup = !space.isPersonal;
    return DefaultTabController(
      length: isGroup ? 2 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text(project.name),
          actions: [
            if (canEdit)
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'template') {
                    await saveProjectAsTemplate(context, space.id, project);
                    return;
                  }
                  if (v == 'edit') {
                    final r = await showProjectEditor(context, project: project);
                    if (r != null && context.mounted) {
                      fire(context, () => data.repo.updateProject(space.id, project.id,
                          name: r.name, description: r.description, color: r.color));
                    }
                  } else {
                    final ok = await confirm(context, context.tr('deleteProjectConfirm', {'name': project.name}),
                        okLabel: context.tr('delete'), danger: true);
                    if (!ok || !context.mounted) return;
                    Navigator.pop(context);
                    fire(context, () => data.repo.deleteProject(space.id, project.id));
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(value: 'edit', child: Text(ctx.tr('editProject'))),
                  PopupMenuItem(value: 'template', child: Text(ctx.tr('saveAsTemplate'))),
                  PopupMenuItem(value: 'delete', child: Text(ctx.tr('deleteProject'))),
                ],
              ),
          ],
          bottom: isGroup
              ? TabBar(tabs: [Tab(child: FitText(context.tr('tasks'))), Tab(child: FitText(context.tr('chat')))])
              : null,
        ),
        floatingActionButton: Builder(builder: (context) {
          final tc = DefaultTabController.of(context);
          return AnimatedBuilder(
            animation: tc,
            builder: (context, _) => AnimatedScale(
              duration: const Duration(milliseconds: 200),
              scale: tc.index == 0 ? 1 : 0,
              child: FloatingActionButton(
                heroTag: 'fab-project',
                tooltip: context.tr('newTask'),
                onPressed: tc.index == 0
                    ? () => showQuickAdd(context, spaceId: space.id, projectId: project.id)
                    : null,
                child: const Icon(Icons.add_rounded),
              ),
            ),
          );
        }),
        body: isGroup
            ? TabBarView(children: [
                tasksView,
                ChatView(space: space, projectId: project.id, projectName: project.name),
              ])
            : tasksView,
      ),
    );
  }
}

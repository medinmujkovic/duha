import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../models/space.dart';
import '../models/task.dart';
import '../screens/task_detail_screen.dart';
import '../services/app_data.dart';
import 'check_button.dart';
import 'confetti.dart';
import 'helpers.dart';

/// Kartica zadatka u listama.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.space,
    this.showSpace = false,
    this.showProject = true,
    this.index = 0,
  });

  final TaskItem task;
  final Space? space;
  final bool showSpace;
  final bool showProject;

  /// Redni broj u listi, za postepeno pojavljivanje.
  final int index;

  /// Označavanje (ili poništavanje) zadatka, odnosno vlastitog dijela.
  static void toggle(BuildContext context, TaskItem task) {
    final data = context.read<AppData>();
    if (!TaskLogic.canToggle(task, data.uid)) {
      showSnack(context, context.tr('notAllowed'));
      return;
    }
    final done =
        task.type == TaskType.shared ? task.parts[data.uid]?.done != true : !task.isDone;
    try {
      final next = data.repo.toggle(task, data.uid, data.displayName, done);
      if (next.isDone && !task.isDone && task.type == TaskType.shared) celebrate(context);
      if (done) {
        showSnack(
          context,
          next.isDone && task.type == TaskType.shared
              ? context.tr('completedAuto')
              : '${context.tr('statusDone')}: ${task.title}',
          action: SnackBarAction(
            label: context.tr('reopen'),
            onPressed: () => data.repo.toggle(next, data.uid, data.displayName, false),
          ),
        );
      }
    } catch (e) {
      showSnack(context, friendlyError(context.lang, e));
    }
  }

  static void open(BuildContext context, TaskItem t) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => TaskDetailScreen(spaceId: t.spaceId, taskId: t.id)),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final data = context.read<AppData>();
    final uid = data.uid;
    final overdue = TaskLogic.isOverdue(task, DateTime.now());
    final shared = task.type == TaskType.shared;
    final checked = shared ? task.parts[uid]?.done == true : task.isDone;
    final project = showProject ? data.projectById(task.spaceId, task.projectId) : null;

    final meta = <Widget>[];
    final due = task.dueDate;
    if (due != null) {
      meta.add(_Meta(
        icon: task.recurrence == Recurrence.none ? Icons.event_outlined : Icons.repeat_rounded,
        text: formatDue(context, due, task.hasDueTime),
        color: overdue ? cs.error : null,
      ));
    }
    if (shared) {
      meta.add(_Meta(
        icon: Icons.groups_2_outlined,
        text: context.tr('partsProgress',
            {'done': '${TaskLogic.doneParts(task)}', 'total': '${task.assigneeIds.length}'}),
      ));
    }
    if (task.checklist.isNotEmpty) {
      final d = task.checklist.where((c) => c.done).length;
      meta.add(_Meta(icon: Icons.checklist_rounded, text: '$d/${task.checklist.length}'));
    }
    if (task.commentCount > 0) {
      meta.add(_Meta(icon: Icons.chat_bubble_outline_rounded, text: '${task.commentCount}'));
    }
    if (project != null) {
      meta.add(_Dot(color: Color(project.colorValue), text: project.name));
    }
    if (showSpace && space != null && !space!.isPersonal) {
      meta.add(_Meta(icon: Icons.workspaces_outline, text: space!.name));
    }
    for (final tag in task.tags.take(3)) {
      meta.add(_Meta(icon: Icons.tag_rounded, text: tag));
    }

    final tile = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Material(
        color: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => open(context, task),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 14, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckButton(
                  checked: checked,
                  progress: shared ? TaskLogic.progress(task) : null,
                  color: priorityColor(task.priority, cs),
                  onTap: () => toggle(context, task),
                  semanticLabel: task.title,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 250),
                          style: (tt.bodyLarge ?? const TextStyle()).copyWith(
                            fontWeight: FontWeight.w500,
                            decoration: task.isDone ? TextDecoration.lineThrough : null,
                            color: task.isDone ? cs.onSurfaceVariant : cs.onSurface,
                          ),
                          child: Text(task.title),
                        ),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(spacing: 12, runSpacing: 4, children: meta),
                        ],
                      ],
                    ),
                  ),
                ),
                if (task.assigneeIds.isNotEmpty && space != null && !space!.isPersonal)
                  Padding(
                    padding: const EdgeInsets.only(top: 12, left: 8),
                    child: AvatarStack(task: task, space: space!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return tile
        .animate(key: ValueKey('a${task.id}'))
        .fadeIn(duration: 260.ms, delay: (index.clamp(0, 10) * 30).ms)
        .slideY(begin: 0.08, end: 0, curve: Curves.easeOutCubic);
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c)),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 5),
      Flexible(
        child: Text(text,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
    ]);
  }
}

class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.task, required this.space});

  final TaskItem task;
  final Space space;

  @override
  Widget build(BuildContext context) {
    final ids = task.assigneeIds.take(3).toList();
    return SizedBox(
      width: 18.0 * ids.length + 10,
      height: 28,
      child: Stack(children: [
        for (var i = 0; i < ids.length; i++)
          Positioned(
            left: 18.0 * i,
            child: MemberAvatar(
              name: space.nameOf(ids[i]),
              radius: 13,
              done: task.type == TaskType.shared && task.parts[ids[i]]?.done == true,
            ),
          ),
      ]),
    );
  }
}

/// Lista zadataka po sekcijama (kasni, u toku, za uraditi, završeno).
class TaskSections extends StatelessWidget {
  const TaskSections({
    super.key,
    required this.space,
    required this.open,
    this.done = const [],
    this.showProject = true,
    this.header,
    this.empty,
  });

  final Space space;
  final List<TaskItem> open;
  final List<TaskItem> done;
  final bool showProject;
  final Widget? header;
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final overdue = open.where((t) => TaskLogic.isOverdue(t, now)).toList();
    final progress = open.where((t) => !overdue.contains(t) && t.status == TaskStatus.inProgress).toList();
    final todo = open.where((t) => !overdue.contains(t) && t.status == TaskStatus.todo).toList();
    var i = 0;
    List<Widget> section(String label, List<TaskItem> list, {Color? color}) => [
          if (list.isNotEmpty) SectionHeader(label, color: color, count: list.length),
          for (final t in list)
            TaskTile(task: t, space: space, showProject: showProject, index: i++),
        ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        ?header,
        if (open.isEmpty && done.isEmpty)
          empty ?? EmptyState(icon: Icons.inbox_outlined, text: context.tr('emptyList')),
        ...section(context.tr('overdue'), overdue, color: cs.error),
        ...section(context.tr('statusInProgress'), progress, color: cs.primary),
        ...section(context.tr('statusTodo'), todo),
        ...section(context.tr('statusDone'), done),
      ],
    );
  }
}

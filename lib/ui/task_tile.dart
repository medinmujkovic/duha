import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/description_logic.dart';
import '../logic/task_logic.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../screens/task_detail_screen.dart';
import '../services/app_data.dart';
import 'app_icons.dart';
import 'check_button.dart';
import 'confetti.dart';
import 'helpers.dart';
import 'palette.dart';

/// Red zadatka u listama: kvačica, naslov i oznake svojstava ispod.
///
/// Prevlačenje udesno završava zadatak. Ulijevo ga pomjera za danas (ako
/// kasni) ili za sutra.
class TaskTile extends StatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.project,
    this.showProject = false,
    this.showSection = false,
    this.showPath = false,
    this.depth = 0,
    this.childCount = 0,
    this.collapsed = false,
    this.onToggleCollapse,
  });

  final TaskItem task;
  final Project? project;

  /// Prikaži projekat (u zbirnim listama: Danas, Kalendar, Pretraga).
  final bool showProject;
  final bool showSection;

  /// Prikaži nadređeni zadatak ("Selidba ›") kad je ovo podzadatak.
  final bool showPath;

  /// Nivo uvlačenja u listi projekta (0 je glavni zadatak).
  final int depth;

  /// Broj otvorenih podzadataka koji se prikazuju ispod; strelica ih skriva.
  final int childCount;
  final bool collapsed;
  final VoidCallback? onToggleCollapse;

  /// Označavanje (ili poništavanje) zadatka, odnosno vlastitog dijela.
  static void toggle(BuildContext context, TaskItem task) {
    final data = context.read<AppData>();
    if (!TaskLogic.canToggle(task, data.uid)) {
      showSnack(context, context.tr('notAllowed'));
      return;
    }
    final done = task.type == TaskType.shared ? task.parts[data.uid]?.done != true : !task.isDone;
    if (done && data.isBlocked(task)) {
      final names = data.blockersOf(task).map((b) => b.title).join(', ');
      showSnack(context, context.tr('blockedBy', {'tasks': names}));
      return;
    }
    try {
      final next = data.repo.toggle(
        task,
        data.uid,
        data.displayName,
        done,
        openDescendants: done ? data.openDescendants(task) : const [],
      );
      if (next.isDone && !task.isDone && task.type == TaskType.shared) celebrate(context);
      if (done) {
        showSnack(
          context,
          next.isDone && task.type == TaskType.shared
              ? context.tr('completedAuto')
              : context.tr('doneSnack', {'task': task.title}),
          action: SnackBarAction(
            label: context.tr('undo'),
            onPressed: () => data.repo.toggle(next, data.uid, data.displayName, false),
          ),
        );
      }
    } catch (e) {
      showSnack(context, friendlyError(context.lang, e));
    }
  }

  static void open(BuildContext context, TaskItem t) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => TaskDetailScreen(projectId: t.projectId, taskId: t.id),
    ),
  );

  /// Pomjera rok na dan [day] (vrijeme ostaje), uz "Poništi".
  static void reschedule(BuildContext context, TaskItem task, DateTime day, String message) {
    final data = context.read<AppData>();
    HapticFeedback.selectionClick();
    fire(context, () => data.repo.reschedule([task], day));
    showSnack(
      context,
      message,
      action: SnackBarAction(label: context.tr('undo'), onPressed: () => data.repo.updateTask(task, task)),
    );
  }

  @override
  State<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends State<TaskTile> {
  /// Kvačica je već označena, a upis čeka kraj animacije.
  bool _pending = false;

  TaskItem get task => widget.task;

  bool _checked(String uid) => task.type == TaskType.shared ? task.parts[uid]?.done == true : task.isDone;

  void _tap() {
    final data = context.read<AppData>();
    if (_checked(data.uid) || !TaskLogic.canToggle(task, data.uid) || data.isBlocked(task)) {
      TaskTile.toggle(context, task);
      return;
    }
    // Prvo se vidi kvačica i precrtan naslov, pa zadatak nestaje iz liste.
    setState(() => _pending = true);
    HapticFeedback.mediumImpact();
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      TaskTile.toggle(context, task);
      if (mounted) setState(() => _pending = false);
    });
  }

  bool get _canReschedule {
    final data = context.read<AppData>();
    final p = widget.project;
    return !task.isDone && (task.createdBy == data.uid || p == null || !p.isShared || p.canManage(data.uid));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final data = context.watch<AppData>();
    final uid = data.uid;
    final project = widget.project;
    final now = DateTime.now();
    final overdue = TaskLogic.isOverdue(task, now);
    final shared = task.type == TaskType.shared;
    final blocked = !task.isDone && data.isBlocked(task);
    final checked = _pending || _checked(uid);
    final struck = task.isDone || (_pending && !shared);
    final muted = cs.onSurfaceVariant;

    final meta = <Widget>[];
    Widget item(IconData icon, String text, {Color? color, Widget? leading}) =>
        _Meta(icon: icon, text: text, color: color ?? muted, leading: leading);

    if (widget.showPath) {
      final path = data.ancestors(task);
      if (path.isNotEmpty) meta.add(item(AppIcons.subtasks, '${path.last.title} ›'));
    }
    final due = task.dueDate;
    if (due != null) {
      final c = overdue ? cs.error : (TaskLogic.dayOf(due) == TaskLogic.dayOf(now) ? cs.primary : muted);
      var text = formatDue(context, due, task.hasDueTime);
      final end = task.endDate;
      if (end != null) {
        text += TaskLogic.dayOf(end) == TaskLogic.dayOf(due) && task.hasDueTime
            ? '–${formatTime(context, end)}'
            : ' – ${formatDue(context, end, false)}';
      }
      meta.add(item(task.recurrence == Recurrence.none ? AppIcons.due : AppIcons.repeat, text, color: c));
    }
    if (task.reminders.isNotEmpty && due != null) meta.add(item(AppIcons.reminder, '${task.reminders.length}'));
    if (task.estimateMinutes > 0) meta.add(item(AppIcons.estimate, estimateLabel(context, task.estimateMinutes)));
    if (task.subCount > 0) {
      meta.add(
        item(
          AppIcons.subtasks,
          '${task.subDone}/${task.subCount}',
          color: task.subDone == task.subCount ? context.duha.success : muted,
        ),
      );
    }
    final (boxDone, boxTotal) = DescriptionLogic.progress(task.description);
    if (boxTotal > 0) {
      meta.add(item(Icons.checklist_rounded, '$boxDone/$boxTotal'));
    } else if (task.description.trim().isNotEmpty) {
      meta.add(Icon(AppIcons.description, size: 15, color: muted));
    }
    if (task.commentCount > 0) meta.add(item(AppIcons.comments, '${task.commentCount}'));
    if (shared) meta.add(item(AppIcons.shared, '${TaskLogic.doneParts(task)}/${task.assigneeIds.length}'));
    if (blocked) meta.add(item(AppIcons.blocked, context.tr('waiting'), color: cs.tertiary));
    for (final tag in task.tags) {
      final style = data.tagStyle(tag);
      final c = style == null || style.color == 0 ? muted : Color(style.color);
      meta.add(
        item(
          AppIcons.tag,
          tag,
          color: c,
          leading: style != null && style.emoji.isNotEmpty
              ? Text(style.emoji, style: const TextStyle(fontSize: 13))
              : null,
        ),
      );
    }
    if (widget.showSection && project != null) {
      final s = project.sectionById(task.sectionId);
      if (s != null) meta.add(item(AppIcons.section, s.name));
    }
    if (widget.showProject && project != null) {
      meta.add(
        item(
          AppIcons.project,
          projectName(context, project),
          color: Color(project.colorValue),
          leading: project.emoji.isEmpty ? null : Text(project.emoji, style: const TextStyle(fontSize: 13)),
        ),
      );
    }

    final row = InkWell(
      onTap: () => TaskTile.open(context, task),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8.0 + 26.0 * widget.depth, 4, 16, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: blocked ? 0.45 : 1,
              child: CheckButton(
                checked: checked,
                progress: shared ? TaskLogic.progress(task) : null,
                color: priorityColor(task.priority, cs),
                onTap: _tap,
                semanticLabel: task.title,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 11, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: (tt.bodyLarge ?? const TextStyle()).copyWith(
                        fontWeight: FontWeight.w500,
                        decoration: struck ? TextDecoration.lineThrough : null,
                        decorationColor: muted,
                        color: struck ? muted : cs.onSurface,
                      ),
                      child: Text(task.title),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: meta),
                    ],
                  ],
                ),
              ),
            ),
            if (task.assigneeIds.isNotEmpty && project != null && project.isShared)
              Padding(
                padding: const EdgeInsets.only(top: 12, left: 10),
                child: AvatarStack(task: task, project: project),
              ),
            if (widget.childCount > 0)
              IconButton(
                tooltip: context.tr(widget.collapsed ? 'showSubtasks' : 'hideSubtasks'),
                visualDensity: VisualDensity.compact,
                onPressed: widget.onToggleCollapse,
                icon: AnimatedRotation(
                  turns: widget.collapsed ? -0.25 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: const Icon(Icons.expand_more_rounded),
                ),
              ),
          ],
        ),
      ),
    );

    final canReschedule = _canReschedule;
    final today = DateTime(now.year, now.month, now.day);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: _pending ? 0.55 : 1,
      child: Dismissible(
        key: ValueKey('swipe-${task.projectId}-${task.id}'),
        direction: canReschedule ? DismissDirection.horizontal : DismissDirection.startToEnd,
        dismissThresholds: const {DismissDirection.startToEnd: 0.3, DismissDirection.endToStart: 0.3},
        background: _SwipeBg(
          color: context.duha.success,
          icon: Icons.check_rounded,
          label: context.tr('statusDone'),
          alignment: Alignment.centerLeft,
        ),
        secondaryBackground: _SwipeBg(
          color: context.duha.accent,
          icon: overdue ? AppIcons.today : Icons.wb_twilight_rounded,
          label: context.tr(overdue ? 'today' : 'tomorrow'),
          alignment: Alignment.centerRight,
        ),
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.startToEnd) {
            _tap();
          } else if (overdue) {
            TaskTile.reschedule(context, task, today, context.tr('movedToday', {'task': task.title}));
          } else {
            TaskTile.reschedule(
              context,
              task,
              today.add(const Duration(days: 1)),
              context.tr('movedTomorrow', {'task': task.title}),
            );
          }
          return false;
        },
        child: row,
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, required this.color, this.leading});

  final IconData icon;
  final String text;
  final Color color;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        leading ?? Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _SwipeBg extends StatelessWidget {
  const _SwipeBg({required this.color, required this.icon, required this.label, required this.alignment});

  final Color color;
  final IconData icon;
  final String label;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final on = ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black87;
    final left = alignment == Alignment.centerLeft;
    return Container(
      color: color,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!left)
            Text(
              label,
              style: TextStyle(color: on, fontWeight: FontWeight.w700),
            ),
          if (!left) const SizedBox(width: 8),
          Icon(icon, color: on),
          if (left) const SizedBox(width: 8),
          if (left)
            Text(
              label,
              style: TextStyle(color: on, fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }
}

class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.task, required this.project});

  final TaskItem task;
  final Project project;

  @override
  Widget build(BuildContext context) {
    final ids = task.assigneeIds.take(3).toList();
    return SizedBox(
      width: 18.0 * ids.length + 10,
      height: 28,
      child: Stack(
        children: [
          for (var i = 0; i < ids.length; i++)
            Positioned(
              left: 18.0 * i,
              child: MemberAvatar(
                name: project.nameOf(ids[i]),
                radius: 13,
                done: task.type == TaskType.shared && task.parts[ids[i]]?.done == true,
              ),
            ),
        ],
      ),
    );
  }
}

/// Lista zadataka u zbirnim prikazima (Danas, Kalendar, Pretraga): svaki
/// zadatak sa svojim projektom.
class TaskListSection extends StatelessWidget {
  const TaskListSection({super.key, required this.title, required this.tasks, this.color, this.trailing});

  final String title;
  final List<TaskItem> tasks;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    final data = context.read<AppData>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title, color: color, count: tasks.length, trailing: trailing),
        for (final t in tasks)
          TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
      ],
    );
  }
}

import 'package:flutter/services.dart';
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
import 'palette.dart';

/// Red zadatka u listama: kvačica, naslov i jedan red podataka.
///
/// Prevlačenje udesno završava zadatak, ulijevo ga pomjera za sutra.
class TaskTile extends StatefulWidget {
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

  /// Redni broj u listi (zadržano radi postojećih poziva).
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
        MaterialPageRoute(builder: (_) => TaskDetailScreen(spaceId: t.spaceId, taskId: t.id)),
      );

  @override
  State<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends State<TaskTile> {
  /// Kvačica je već označena, a upis čeka kraj animacije.
  bool _pending = false;

  TaskItem get task => widget.task;

  bool _checked(String uid) =>
      task.type == TaskType.shared ? task.parts[uid]?.done == true : task.isDone;

  void _tap() {
    final data = context.read<AppData>();
    if (_checked(data.uid) || !TaskLogic.canToggle(task, data.uid)) {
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

  bool get _canPostpone {
    final data = context.read<AppData>();
    return !task.isDone && (task.createdBy == data.uid || (widget.space?.isPersonal ?? false));
  }

  void _postpone() {
    final data = context.read<AppData>();
    final now = DateTime.now();
    final old = task.dueDate;
    final tomorrow = DateTime(now.year, now.month, now.day + 1, old?.hour ?? 0, old?.minute ?? 0);
    HapticFeedback.selectionClick();
    fire(context, () => data.repo.updateTask(task, task.copyWith(dueDate: tomorrow, hasDueTime: task.hasDueTime)));
    showSnack(context, context.tr('movedTomorrow', {'task': task.title}),
        action: SnackBarAction(
          label: context.tr('undo'),
          onPressed: () => data.repo.updateTask(task, task),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final data = context.read<AppData>();
    final uid = data.uid;
    final space = widget.space;
    final overdue = TaskLogic.isOverdue(task, DateTime.now());
    final shared = task.type == TaskType.shared;
    final checked = _pending || _checked(uid);
    final struck = task.isDone || (_pending && !shared);
    final project = widget.showProject ? data.projectById(task.spaceId, task.projectId) : null;
    final muted = cs.onSurfaceVariant;

    // Jedan red podataka; ako ne stane, kraj se skrati, ništa ne izlazi iz okvira.
    final spans = <InlineSpan>[];
    void add(InlineSpan s) {
      if (spans.isNotEmpty) spans.add(const TextSpan(text: '   '));
      spans.add(s);
    }

    WidgetSpan icon(IconData i, Color c) => WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(padding: const EdgeInsets.only(right: 4), child: Icon(i, size: 15, color: c)),
        );

    final due = task.dueDate;
    if (due != null) {
      final c = overdue ? cs.error : (TaskLogic.dayOf(due) == TaskLogic.dayOf(DateTime.now()) ? cs.primary : muted);
      add(TextSpan(children: [
        icon(task.recurrence == Recurrence.none ? Icons.event_rounded : Icons.repeat_rounded, c),
        TextSpan(text: formatDue(context, due, task.hasDueTime), style: TextStyle(color: c, fontWeight: FontWeight.w600)),
      ]));
    }
    if (shared) {
      add(TextSpan(children: [
        icon(Icons.diversity_3_rounded, muted),
        TextSpan(text: '${TaskLogic.doneParts(task)}/${task.assigneeIds.length}'),
      ]));
    }
    if (task.checklist.isNotEmpty) {
      final d = task.checklist.where((c) => c.done).length;
      add(TextSpan(children: [icon(Icons.checklist_rounded, muted), TextSpan(text: '$d/${task.checklist.length}')]));
    }
    if (task.commentCount > 0) {
      add(TextSpan(children: [icon(Icons.chat_bubble_outline_rounded, muted), TextSpan(text: '${task.commentCount}')]));
    }
    if (project != null) {
      add(TextSpan(children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 5),
            decoration: BoxDecoration(color: Color(project.colorValue), shape: BoxShape.circle),
          ),
        ),
        TextSpan(text: project.name),
      ]));
    }
    if (widget.showSpace && space != null && !space.isPersonal) {
      add(TextSpan(children: [icon(Icons.groups_rounded, muted), TextSpan(text: space.name)]));
    }

    final row = InkWell(
      onTap: () => TaskTile.open(context, task),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 20, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckButton(
              checked: checked,
              progress: shared ? TaskLogic.progress(task) : null,
              color: priorityColor(task.priority, cs),
              onTap: _tap,
              semanticLabel: task.title,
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
                      child: Text(task.title, maxLines: 3, overflow: TextOverflow.ellipsis),
                    ),
                    if (spans.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(children: spans),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.bodySmall?.copyWith(color: muted),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (task.assigneeIds.isNotEmpty && space != null && !space.isPersonal)
              Padding(
                padding: const EdgeInsets.only(top: 12, left: 10),
                child: AvatarStack(task: task, space: space),
              ),
          ],
        ),
      ),
    );

    final canPostpone = _canPostpone;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: _pending ? 0.55 : 1,
      child: Dismissible(
        key: ValueKey('swipe-${task.spaceId}-${task.id}'),
        direction: canPostpone ? DismissDirection.horizontal : DismissDirection.startToEnd,
        dismissThresholds: const {DismissDirection.startToEnd: 0.3, DismissDirection.endToStart: 0.3},
        background: _SwipeBg(
          color: context.duha.success,
          icon: Icons.check_rounded,
          label: context.tr('statusDone'),
          alignment: Alignment.centerLeft,
        ),
        secondaryBackground: _SwipeBg(
          color: context.duha.accent,
          icon: Icons.wb_twilight_rounded,
          label: context.tr('tomorrow'),
          alignment: Alignment.centerRight,
        ),
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.startToEnd) {
            _tap();
          } else {
            _postpone();
          }
          return false;
        },
        child: row,
      ),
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
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (!left) Text(label, style: TextStyle(color: on, fontWeight: FontWeight.w700)),
        if (!left) const SizedBox(width: 8),
        Icon(icon, color: on),
        if (left) const SizedBox(width: 8),
        if (left) Text(label, style: TextStyle(color: on, fontWeight: FontWeight.w700)),
      ]),
    );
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

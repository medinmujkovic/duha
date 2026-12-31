import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../logic/ics.dart';
import '../logic/description_logic.dart';
import '../logic/quick_add_parser.dart';
import '../logic/task_logic.dart';
import '../models/activity.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/app_icons.dart';
import '../ui/helpers.dart';
import '../ui/schedule_sheet.dart';
import '../ui/quick_add.dart';
import '../ui/task_tile.dart';
import 'focus_screen.dart';
import 'project_screen.dart';
import 'task_editor_screen.dart';

class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({super.key, required this.projectId, required this.taskId});

  final String projectId;
  final String taskId;

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  late final Stream<TaskItem?> _taskStream;
  late final Stream<List<Comment>> _commentStream;
  late final Stream<List<TaskItem>> _childStream;
  final _comment = TextEditingController();

  @override
  void initState() {
    super.initState();
    final repo = context.read<AppData>().repo;
    _taskStream = repo.streamTask(widget.projectId, widget.taskId);
    _commentStream = repo.streamComments(widget.projectId, widget.taskId);
    _childStream = repo.streamChildren(widget.projectId, widget.taskId);
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _sendComment(TaskItem t) {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    final c = context.read<AppData>();
    final p = c.projectById(t.projectId);
    final mentions = p == null
        ? const <String>[]
        : QuickAddParser.mentionedIds(text, p.memberNames).where((id) => id != c.uid).toList();
    fire(context, () => c.repo.addComment(t, c.uid, c.displayName, text, mentions: mentions));
    _comment.clear();
  }

  Future<void> _delete(TaskItem t) async {
    final data = context.read<AppData>();
    final below = data.openDescendants(t);
    final ok = await confirm(
      context,
      below.isEmpty
          ? context.tr('deleteTaskConfirm', {'title': t.title})
          : context.tr('deleteTaskWithSubtasks', {'title': t.title, 'n': '${below.length}'}),
      okLabel: context.tr('delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    Navigator.of(context).pop();
    try {
      await data.repo.deleteTask(t, descendants: below);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(lang, e))));
    }
  }

  Future<void> _move(TaskItem t) async {
    final data = context.read<AppData>();
    final from = data.projectById(t.projectId);
    if (from != null && from.isShared && t.commentCount > 0) {
      showSnack(context, context.tr('moveHasComments'));
      return;
    }
    final target = await showModalBottomSheet<Project>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 8),
            child: Text(ctx.tr('moveTo'), style: Theme.of(ctx).textTheme.titleLarge),
          ),
          for (final p in data.projects)
            if (p.id != t.projectId)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
                leading: ProjectBadge(project: p, size: 34),
                title: Text(projectName(ctx, p)),
                onTap: () => Navigator.pop(ctx, p),
              ),
        ],
      ),
    );
    if (target == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    final done = context.tr('movedTo', {'name': projectName(context, target)});
    Navigator.of(context).pop();
    try {
      await data.repo.moveTask(t, target.id, descendants: data.openDescendants(t));
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(lang, e))));
    }
  }

  void _edit(TaskItem t) =>
      Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => TaskEditorScreen(task: t)));

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AppData>();
    return StreamBuilder<TaskItem?>(
      stream: _taskStream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(icon: Icons.lock_outline, text: context.tr('notAllowed')),
          );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final t = snap.data;
        if (t == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(icon: Icons.delete_outline, text: context.tr('taskNotFound')),
          );
        }
        final p = c.projectById(t.projectId);
        final canEdit = p != null && (!p.isShared || t.createdBy == c.uid || p.canManage(c.uid));
        final color = p == null ? Theme.of(context).colorScheme.primary : Color(p.colorValue);
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Color.alphaBlend(color.withValues(alpha: 0.10), Theme.of(context).colorScheme.surface),
            titleSpacing: 4,
            title: p == null ? null : _Breadcrumb(task: t, project: p),
            actions: [
              if (canEdit)
                IconButton(
                  tooltip: context.tr('edit'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _edit(t),
                ),
              PopupMenuButton<String>(
                tooltip: context.tr('more'),
                onSelected: (v) => switch (v) {
                  'move' => _move(t),
                  'subtask' => showQuickAdd(context, parent: t),
                  'duplicate' => _duplicate(t),
                  'export' => _exportOne(t),
                  _ => _delete(t),
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(value: 'subtask', child: Text(ctx.tr('addSubtask'))),
                  PopupMenuItem(value: 'duplicate', child: Text(ctx.tr('duplicate'))),
                  if (t.dueDate != null) PopupMenuItem(value: 'export', child: Text(ctx.tr('addToCalendar'))),
                  if (canEdit && t.parentId == null) PopupMenuItem(value: 'move', child: Text(ctx.tr('moveTo'))),
                  if (canEdit) PopupMenuItem(value: 'delete', child: Text(ctx.tr('delete'))),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(child: _body(context, t, p, c.uid, canEdit)),
              _commentInput(context, t),
            ],
          ),
        );
      },
    );
  }

  /// Kopija zadatka (bez komentara, završetka i fokusa) u istom projektu.
  void _duplicate(TaskItem t) {
    final data = context.read<AppData>();
    final copy = TaskItem(
      id: '',
      projectId: t.projectId,
      sectionId: t.sectionId,
      parentId: t.parentId,
      title: context.tr('copyOf', {'title': t.title}),
      description: DescriptionLogic.uncheckAll(t.description),
      type: t.type,
      assigneeIds: t.assigneeIds,
      priority: t.priority,
      dueDate: t.dueDate,
      hasDueTime: t.hasDueTime,
      endDate: t.endDate,
      reminders: t.reminders,
      estimateMinutes: t.estimateMinutes,
      tags: t.tags,
      links: t.links,
      recurrence: t.recurrence,
      repeatEvery: t.repeatEvery,
      repeatDays: t.repeatDays,
      custom: t.custom,
      createdBy: data.uid,
    );
    final id = data.createTask(copy);
    showSnack(context, context.tr('duplicated'));
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TaskDetailScreen(projectId: t.projectId, taskId: id),
      ),
    );
  }

  /// Jedan zadatak u kalendar telefona ili računara (.ics).
  Future<void> _exportOne(TaskItem t) async {
    final data = context.read<AppData>();
    final p = data.projectById(t.projectId);
    final ics = Ics.build([t], projectNames: {if (p != null && !p.isInbox) p.id: p.name});
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(Uint8List.fromList(utf8.encode(ics)), mimeType: 'text/calendar', name: 'duha.ics')],
          fileNameOverrides: const ['duha.ics'],
          subject: t.title,
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  Future<void> _schedule(TaskItem t) async {
    final data = context.read<AppData>();
    final s = await showScheduleSheet(context, Schedule.of(t));
    if (s == null || !mounted) return;
    final next = s.applyTo(t);
    if (next == t) return;
    fire(context, () => data.repo.updateTask(t, next));
  }

  Widget _pad(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: pagePadding),
    child: child,
  );

  Widget _body(BuildContext context, TaskItem t, Project? p, String uid, bool canEdit) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final data = context.watch<AppData>();
    final canToggle = TaskLogic.canToggle(t, uid);
    final shared = t.type == TaskType.shared;
    final myPartDone = t.parts[uid]?.done == true;
    final now = DateTime.now();
    final overdue = TaskLogic.isOverdue(t, now);
    final blockers = data.blockersOf(t);
    final due = t.dueDate;

    final String actionLabel;
    final IconData actionIcon;
    if (shared) {
      actionLabel = context.tr(myPartDone ? 'undoMyPart' : 'markMyPartDone');
      actionIcon = myPartDone ? Icons.undo : Icons.check_circle_outline;
    } else {
      actionLabel = context.tr(t.isDone ? 'reopen' : 'markDone');
      actionIcon = t.isDone ? Icons.undo : Icons.check_circle_outline;
    }

    final props = <Widget>[];
    void prop(IconData icon, String text, {Color? color, Widget? leading, VoidCallback? onTap}) => props.add(
      PropertyChip(
        icon: icon,
        text: text,
        color: color,
        leading: leading,
        onTap: canEdit ? (onTap ?? () => _edit(t)) : null,
      ),
    );
    if (due != null) {
      var text = formatDue(context, due, t.hasDueTime);
      final end = t.endDate;
      if (end != null) {
        text += TaskLogic.dayOf(end) == TaskLogic.dayOf(due) && t.hasDueTime
            ? '–${formatTime(context, end)}'
            : ' – ${formatDue(context, end, t.hasDueTime)}';
      }
      prop(
        end == null ? AppIcons.due : AppIcons.duration,
        text,
        color: overdue ? cs.error : cs.primary,
        onTap: () => _schedule(t),
      );
    }
    if (t.recurrence != Recurrence.none) prop(AppIcons.repeat, taskRecurrence(context, t), onTap: () => _schedule(t));
    for (final r in t.reminders) {
      if (due != null) prop(AppIcons.reminder, reminderLabel(context, r), onTap: () => _schedule(t));
    }
    prop(AppIcons.priority, priorityLabel(context, t.priority), color: priorityColor(t.priority, cs));
    if (t.estimateMinutes > 0) prop(AppIcons.estimate, estimateLabel(context, t.estimateMinutes));
    for (final tag in t.tags) {
      final s = data.tagStyle(tag);
      prop(
        AppIcons.tag,
        tag,
        color: s == null || s.color == 0 ? null : Color(s.color),
        leading: s != null && s.emoji.isNotEmpty ? Text(s.emoji) : null,
      );
    }
    if (p != null && p.isShared) prop(AppIcons.shared, typeLabel(context, t.type));
    if (t.focusMinutes > 0) prop(AppIcons.focus, formatMinutes(context, t.focusMinutes));

    final inPlan = data.myDayKeys.contains(AppData.taskKey(t));

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 24),
      children: [
        _pad(
          Text(
            t.title,
            style: tt.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              decoration: t.isDone ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _pad(Wrap(spacing: 8, runSpacing: 8, children: props)),
        if (blockers.isNotEmpty) ...[
          const SizedBox(height: 14),
          _pad(
            Material(
              color: cs.tertiaryContainer,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(AppIcons.blocked, color: cs.onTertiaryContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('waitingFor'), style: tt.titleSmall?.copyWith(color: cs.onTertiaryContainer)),
                          for (final b in blockers)
                            InkWell(
                              onTap: () => TaskTile.open(context, b),
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '• ${b.title}',
                                  style: tt.bodyMedium?.copyWith(
                                    color: cs.onTertiaryContainer,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],

        // Glavna radnja
        const SizedBox(height: 18),
        _pad(
          FilledButton.icon(
            onPressed: canToggle ? () => TaskTile.toggle(context, t) : null,
            icon: Icon(actionIcon),
            label: Text(actionLabel),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
        ),
        if (!t.isDone) ...[
          const SizedBox(height: 10),
          _pad(
            Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    icon: overdue ? AppIcons.today : AppIcons.due,
                    label: context.tr(overdue ? 'moveToToday' : 'schedule'),
                    color: overdue ? cs.error : null,
                    onTap: overdue
                        ? () => TaskTile.reschedule(
                            context,
                            t,
                            TaskLogic.dayOf(now),
                            context.tr('movedToday', {'task': t.title}),
                          )
                        : (canEdit ? () => _schedule(t) : null),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: inPlan ? Icons.wb_sunny_rounded : AppIcons.plan,
                    label: context.tr(inPlan ? 'inPlan' : 'addToPlanShort'),
                    selected: inPlan,
                    onTap: () {
                      fire(context, () => data.toggleMyDay(t));
                      showSnack(context, context.tr(inPlan ? 'removedFromPlan' : 'addedToPlan', {'task': t.title}));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: AppIcons.focus,
                    label: context.tr('focus'),
                    onTap: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => FocusScreen(task: t))),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Opis sa stavkama za štikliranje
        if (t.description.trim().isNotEmpty) ...[
          SectionHeader(context.tr('description')),
          _pad(DescriptionView(task: t, canEdit: canEdit || canToggle)),
        ],

        // Dijelovi zajedničkog zadatka
        if (shared && p != null) ...[
          SectionHeader(
            context.tr('parts'),
            trailing: Text(
              context.tr('partsProgress', {'done': '${TaskLogic.doneParts(t)}', 'total': '${t.assigneeIds.length}'}),
            ),
          ),
          _pad(
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: TaskLogic.progress(t), minHeight: 8),
            ),
          ),
          const SizedBox(height: 8),
          for (final id in t.assigneeIds)
            CheckboxListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
              value: t.parts[id]?.done == true,
              onChanged: id == uid ? (_) => TaskTile.toggle(context, t) : null,
              secondary: MemberAvatar(name: p.nameOf(id), radius: 18, done: t.parts[id]?.done == true),
              title: Text(id == uid ? '${p.nameOf(id)} (${context.tr('yourPart')})' : p.nameOf(id)),
              subtitle: t.parts[id]?.doneAt != null ? Text(formatDue(context, t.parts[id]!.doneAt!, true)) : null,
            ),
        ] else if (t.assigneeIds.isNotEmpty && p != null && p.isShared) ...[
          SectionHeader(context.tr('assignees')),
          _pad(
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final id in t.assigneeIds)
                  Chip(
                    avatar: MemberAvatar(name: p.nameOf(id), radius: 11),
                    label: Text(p.nameOf(id)),
                  ),
              ],
            ),
          ),
        ],

        // Podzadaci
        StreamBuilder<List<TaskItem>>(
          stream: _childStream,
          builder: (context, snap) {
            final kids = [...(snap.data ?? const <TaskItem>[])]
              ..sort((a, b) => a.isDone == b.isDone ? TaskLogic.compare(a, b) : (a.isDone ? 1 : -1));
            final done = kids.where((k) => k.isDone).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  context.tr('subtasks'),
                  trailing: kids.isEmpty ? null : Text('$done/${kids.length}', style: tt.labelLarge),
                ),
                for (final k in kids) TaskTile(task: k, project: p),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => showQuickAdd(context, parent: t),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(context.tr('addSubtask')),
                    ),
                  ),
                ),
              ],
            );
          },
        ),

        // Vlastita polja
        if (p != null && p.fields.isNotEmpty) ...[
          SectionHeader(context.tr('customFields')),
          for (final f in p.fields)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
              leading: const Icon(AppIcons.field),
              title: Text(f.name),
              subtitle: Text(
                (t.custom[f.id]?.toString() ?? '').isEmpty ? context.tr('notSet') : t.custom[f.id].toString(),
              ),
              onTap: (canEdit || canToggle) ? () => _editField(t, f) : null,
            ),
        ],

        // Linkovi
        if (t.links.isNotEmpty) ...[
          SectionHeader(context.tr('links')),
          for (final l in t.links)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
              leading: const Icon(AppIcons.link),
              title: Text(l.title),
              subtitle: Text(l.url),
              onTap: () => _openUrl(l.url),
            ),
        ],

        if (p != null && p.isShared)
          _pad(
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                context.tr('createdBy', {'name': p.nameOf(t.createdBy)}),
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ),

        // Komentari
        SectionHeader(context.tr('comments')),
        StreamBuilder<List<Comment>>(
          stream: _commentStream,
          builder: (context, snap) {
            final list = snap.data ?? const <Comment>[];
            if (list.isEmpty) return _pad(Text(context.tr('noComments'), style: tt.bodySmall));
            return Column(
              children: [
                for (final cm in list)
                  _CommentTile(
                    comment: cm,
                    mine: cm.authorId == uid,
                    canDelete: cm.authorId == uid || canEdit,
                    onEdit: () async {
                      final text = await promptText(
                        context,
                        title: context.tr('editComment'),
                        label: context.tr('comment'),
                        initial: cm.text,
                        multiline: true,
                      );
                      final clean = text?.trim() ?? '';
                      if (clean.isEmpty || clean == cm.text || !context.mounted) return;
                      fire(context, () => data.repo.editComment(t, cm.id, clean));
                    },
                    onDelete: () async {
                      final ok = await confirm(
                        context,
                        context.tr('deleteCommentConfirm'),
                        okLabel: context.tr('delete'),
                      );
                      if (ok && context.mounted) fire(context, () => data.repo.deleteComment(t, cm.id));
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _editField(TaskItem t, CustomField f) async {
    final cur = t.custom[f.id]?.toString() ?? '';
    String? value;
    if (f.type == FieldType.select) {
      value = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => ListView(
          shrinkWrap: true,
          children: [
            for (final o in ['', ...f.options])
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
                title: Text(o.isEmpty ? ctx.tr('notSet') : o),
                trailing: o == cur ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(ctx, o),
              ),
          ],
        ),
      );
    } else {
      value = await promptText(context, title: f.name, label: f.name, initial: cur);
      if (value != null &&
          f.type == FieldType.number &&
          value.isNotEmpty &&
          num.tryParse(value.replaceAll(',', '.')) == null) {
        if (mounted) showSnack(context, context.tr('notANumber'));
        return;
      }
    }
    if (value == null || !mounted) return;
    final Object? stored = value.isEmpty
        ? null
        : (f.type == FieldType.number ? num.parse(value.replaceAll(',', '.')) : value);
    final repo = context.read<AppData>().repo;
    fire(context, () => repo.setCustomValue(t, f.id, stored));
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _commentInput(BuildContext context, TaskItem t) {
    final cs = Theme.of(context).colorScheme;
    final data = context.read<AppData>();
    return Material(
      color: cs.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(pagePadding - 4, 8, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: MemberAvatar(name: data.displayName, radius: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _comment,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: context.tr('writeComment'),
                    filled: true,
                    fillColor: cs.surfaceContainerHighest,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ListenableBuilder(
                listenable: _comment,
                builder: (context, _) => IconButton.filled(
                  tooltip: context.tr('send'),
                  onPressed: _comment.text.trim().isEmpty ? null : () => _sendComment(t),
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Komentar s vidljivim menijem za ispravku i brisanje.
class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.mine,
    required this.canDelete,
    required this.onEdit,
    required this.onDelete,
  });

  final Comment comment;
  final bool mine;
  final bool canDelete;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final cm = comment;
    final meta = [
      if (cm.createdAt != null) formatDue(context, cm.createdAt!, true),
      if (cm.edited) context.tr('edited'),
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 6, 4, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MemberAvatar(name: cm.authorName, radius: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: mine ? cs.primaryContainer.withValues(alpha: 0.55) : cs.surfaceContainerHigh,
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                  topLeft: Radius.circular(6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(cm.authorName, style: tt.labelLarge),
                      if (meta.isNotEmpty) Text(meta, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SelectableText(cm.text, style: tt.bodyMedium),
                ],
              ),
            ),
          ),
          if (mine || canDelete)
            PopupMenuButton<String>(
              tooltip: context.tr('more'),
              icon: Icon(Icons.more_vert_rounded, color: cs.onSurfaceVariant),
              onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => [
                if (mine)
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.edit_outlined),
                      title: Text(context.tr('edit')),
                    ),
                  ),
                if (canDelete)
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline_rounded, color: cs.error),
                      title: Text(context.tr('delete'), style: TextStyle(color: cs.error)),
                    ),
                  ),
              ],
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

/// Putanja zadatka: projekat › sekcija › nadređeni zadaci. Dodir na projekat
/// otvara projekat, dodir na zadatak otvara taj zadatak.
class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.task, required this.project});

  final TaskItem task;
  final Project project;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final section = project.sectionById(task.sectionId);
    final parents = data.ancestors(task);
    Widget crumb(String text, VoidCallback onTap) => InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(text, style: tt.labelLarge),
      ),
    );
    final sep = Text(' › ', style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant));
    return Row(
      children: [
        ProjectBadge(project: project, size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              crumb(projectName(context, project), () {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectScreen(projectId: project.id)));
              }),
              if (section != null) ...[sep, Text(section.name, style: tt.labelLarge)],
              for (final p in parents) ...[sep, crumb(p.title, () => TaskTile.open(context, p))],
            ],
          ),
        ),
      ],
    );
  }
}

/// Opis zadatka: obični redovi kao tekst, a redovi "[ ]" kao kvadratići koji
/// se štikliraju direktno. Dug pritisak na stavku je pretvara u podzadatak.
class DescriptionView extends StatelessWidget {
  const DescriptionView({super.key, required this.task, required this.canEdit});

  final TaskItem task;
  final bool canEdit;

  Future<void> _toSubtask(BuildContext context, int index, String text) async {
    final ok = await confirm(context, context.tr('toSubtaskConfirm', {'item': text}), okLabel: context.tr('toSubtask'));
    if (!ok || !context.mounted) return;
    final data = context.read<AppData>();
    data.createTask(
      TaskItem(
        id: '',
        projectId: task.projectId,
        sectionId: task.sectionId,
        parentId: task.id,
        title: text,
        assigneeIds: task.assigneeIds.isEmpty ? [data.uid] : [...task.assigneeIds],
        createdBy: data.uid,
      ),
    );
    fire(context, () => data.repo.setDescription(task, DescriptionLogic.removeLine(task.description, index)));
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final lines = DescriptionLogic.parse(task.description);
    final repo = context.read<AppData>().repo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, l) in lines.indexed)
          if (l.checkbox)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: canEdit
                  ? () => fire(context, () => repo.setDescription(task, DescriptionLogic.toggle(task.description, i)))
                  : null,
              onLongPress: canEdit ? () => _toSubtask(context, i, l.text) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      l.checked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      color: l.checked ? cs.primary : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          l.text,
                          style: tt.bodyLarge?.copyWith(
                            decoration: l.checked ? TextDecoration.lineThrough : null,
                            color: l.checked ? cs.onSurfaceVariant : null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (l.text.trim().isEmpty)
            const SizedBox(height: 8)
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: SelectableText(l.text, style: tt.bodyLarge),
            ),
        if (canEdit && lines.any((l) => l.checkbox))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(context.tr('checkboxHint'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
      ],
    );
  }
}

/// Jednaka dugmad za glavne radnje zadatka, poravnata s marginama ekrana.
class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.label, this.onTap, this.color, this.selected = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = color ?? (selected ? cs.onPrimaryContainer : cs.onSurface);
    return Material(
      color: selected ? cs.primaryContainer : cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            children: [
              Icon(
                icon,
                color: onTap == null
                    ? cs.onSurface.withValues(alpha: 0.38)
                    : (color ?? (selected ? cs.primary : cs.onSurfaceVariant)),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

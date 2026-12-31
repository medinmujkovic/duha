import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../logic/description_logic.dart';
import '../logic/quick_add_parser.dart';
import '../logic/task_logic.dart';
import '../models/activity.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/app_icons.dart';
import '../ui/helpers.dart';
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
                  _ => _delete(t),
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(value: 'subtask', child: Text(ctx.tr('addSubtask'))),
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
    void prop(IconData icon, String text, {Color? color, Widget? leading}) => props.add(
      PropertyChip(icon: icon, text: text, color: color, leading: leading, onTap: canEdit ? () => _edit(t) : null),
    );
    if (due != null) {
      var text = formatDue(context, due, t.hasDueTime);
      final end = t.endDate;
      if (end != null) {
        text += TaskLogic.dayOf(end) == TaskLogic.dayOf(due) && t.hasDueTime
            ? '–${formatTime(context, end)}'
            : ' – ${formatDue(context, end, t.hasDueTime)}';
      }
      prop(end == null ? AppIcons.due : AppIcons.duration, text, color: overdue ? cs.error : cs.primary);
    }
    if (t.recurrence != Recurrence.none) prop(AppIcons.repeat, taskRecurrence(context, t));
    for (final r in t.reminders) {
      if (due != null) prop(AppIcons.reminder, reminderLabel(context, r));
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (overdue)
                  OutlinedButton.icon(
                    onPressed: () => TaskTile.reschedule(
                      context,
                      t,
                      TaskLogic.dayOf(now),
                      context.tr('movedToday', {'task': t.title}),
                    ),
                    icon: const Icon(AppIcons.today),
                    label: Text(context.tr('moveToToday')),
                  ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => FocusScreen(task: t))),
                  icon: const Icon(AppIcons.focus),
                  label: Text(context.tr('focus')),
                ),
                OutlinedButton.icon(
                  onPressed: () => fire(context, () => data.toggleMyDay(t)),
                  icon: Icon(inPlan ? Icons.wb_sunny_rounded : AppIcons.plan),
                  label: Text(context.tr(inPlan ? 'removeFromPlan' : 'addToPlan')),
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
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
                    leading: MemberAvatar(name: cm.authorName, radius: 16),
                    title: Text(cm.authorName, style: tt.labelLarge),
                    subtitle: Text(cm.text),
                    trailing: cm.createdAt == null
                        ? null
                        : Text(formatDue(context, cm.createdAt!, true), style: tt.bodySmall),
                    onLongPress: (cm.authorId == uid || canEdit)
                        ? () async {
                            final ok = await confirm(
                              context,
                              context.tr('deleteCommentConfirm'),
                              okLabel: context.tr('delete'),
                            );
                            if (ok && context.mounted) fire(context, () => data.repo.deleteComment(t, cm.id));
                          }
                        : null,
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
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _comment,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: context.tr('writeComment'),
                  hintMaxLines: 2,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                ),
              ),
            ),
            IconButton.filled(
              tooltip: context.tr('send'),
              onPressed: () => _sendComment(t),
              icon: const Icon(Icons.send),
            ),
          ],
        ),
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
    data.repo.createTask(
      TaskItem(
        id: '',
        projectId: task.projectId,
        sectionId: task.sectionId,
        parentId: task.id,
        title: text,
        assigneeIds: task.assigneeIds.isEmpty ? [data.uid] : [...task.assigneeIds],
        createdBy: data.uid,
      ),
      data.displayName,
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

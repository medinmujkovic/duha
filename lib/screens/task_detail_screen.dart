import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../logic/quick_add_parser.dart';
import '../logic/task_logic.dart';
import '../models/space.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/helpers.dart';
import '../ui/task_tile.dart';
import 'focus_screen.dart';
import 'task_editor_screen.dart';

class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({super.key, required this.spaceId, required this.taskId});

  final String spaceId;
  final String taskId;

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  late final Stream<TaskItem?> _taskStream;
  late final Stream<List<Comment>> _commentStream;
  final _comment = TextEditingController();

  @override
  void initState() {
    super.initState();
    final repo = context.read<AppData>().repo;
    _taskStream = repo.streamTask(widget.spaceId, widget.taskId);
    _commentStream = repo.streamComments(widget.spaceId, widget.taskId);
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
    final space = c.spaceById(t.spaceId);
    final mentions = space == null
        ? const <String>[]
        : QuickAddParser.mentionedIds(text, space.memberNames).where((id) => id != c.uid).toList();
    fire(context, () => c.repo.addComment(t, c.uid, c.displayName, text, mentions: mentions));
    _comment.clear();
  }

  Future<void> _delete(TaskItem t) async {
    final ok = await confirm(context, context.tr('deleteTaskConfirm', {'title': t.title}),
        okLabel: context.tr('delete'));
    if (!ok || !mounted) return;
    final repo = context.read<AppData>().repo;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    Navigator.of(context).pop();
    try {
      await repo.deleteTask(t);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(lang, e))));
    }
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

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
          return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }
        final t = snap.data;
        if (t == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(icon: Icons.delete_outline, text: context.tr('taskNotFound')),
          );
        }
        final space = c.spaceById(t.spaceId);
        final canEdit = space != null &&
            (space.isPersonal || t.createdBy == c.uid || space.canManage(c.uid));
        return Scaffold(
          appBar: AppBar(
            title: Text(space?.name ?? ''),
            actions: [
              if (canEdit)
                IconButton(
                  tooltip: context.tr('edit'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    fullscreenDialog: true,
                    builder: (_) => TaskEditorScreen(task: t),
                  )),
                ),
              if (canEdit)
                IconButton(
                  tooltip: context.tr('delete'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(t),
                ),
            ],
          ),
          body: Column(
            children: [
              Expanded(child: _body(context, t, space, c.uid, canEdit)),
              _commentInput(context, t),
            ],
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, TaskItem t, Space? space, String uid, bool canEdit) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final canToggle = TaskLogic.canToggle(t, uid);
    final shared = t.type == TaskType.shared;
    final myPartDone = t.parts[uid]?.done == true;
    final overdue = TaskLogic.isOverdue(t, DateTime.now());
    final due = t.dueDate;

    String actionLabel;
    IconData actionIcon;
    if (shared) {
      actionLabel = context.tr(myPartDone ? 'undoMyPart' : 'markMyPartDone');
      actionIcon = myPartDone ? Icons.undo : Icons.check_circle_outline;
    } else {
      actionLabel = context.tr(t.isDone ? 'reopen' : 'markDone');
      actionIcon = t.isDone ? Icons.undo : Icons.check_circle_outline;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Wrap(spacing: 8, runSpacing: 4, children: [
          Chip(
            label: Text(statusLabel(context, t.status)),
            backgroundColor: t.isDone ? cs.primaryContainer : null,
          ),
          Chip(
            avatar: Icon(Icons.flag, size: 16, color: priorityColor(t.priority, cs)),
            label: Text(priorityLabel(context, t.priority)),
          ),
          if (space != null && !space.isPersonal) Chip(label: Text(typeLabel(context, t.type))),
        ]),
        const SizedBox(height: 8),
        Text(
          t.title,
          style: tt.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            decoration: t.isDone ? TextDecoration.lineThrough : null,
          ),
        ),
        if (t.description.isNotEmpty) ...[
          const SizedBox(height: 8),
          SelectableText(t.description, style: tt.bodyLarge),
        ],
        const SizedBox(height: 12),
        if (due != null)
          _InfoRow(
            icon: t.recurrence == Recurrence.none ? Icons.event : Icons.repeat,
            text: formatDue(context, due, t.hasDueTime) +
                (t.recurrence == Recurrence.none ? '' : ', ${taskRecurrence(context, t)}'),
            color: overdue ? cs.error : null,
          ),
        if (t.tags.isNotEmpty)
          _InfoRow(icon: Icons.sell_outlined, text: t.tags.join(', ')),
        if (space != null && !space.isPersonal)
          _InfoRow(
            icon: Icons.person_outline,
            text: context.tr('createdBy', {'name': space.nameOf(t.createdBy)}),
          ),
        if (t.isDone && t.completedBy != null && space != null)
          _InfoRow(
            icon: Icons.task_alt,
            text: shared
                ? context.tr('completedAuto')
                : context.tr('completedBy', {'name': space.nameOf(t.completedBy!)}),
            color: cs.primary,
          ),

        // Glavna radnja
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: canToggle ? () => TaskTile.toggle(context, t) : null,
          icon: Icon(actionIcon),
          label: Text(actionLabel),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
        if (!t.isDone) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => FocusScreen(task: t))),
                icon: const Icon(Icons.timer_outlined),
                label: FitText(context.tr('focus')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Builder(builder: (context) {
                final data = context.watch<AppData>();
                final inPlan = data.myDayKeys.contains(AppData.taskKey(t));
                return OutlinedButton.icon(
                  onPressed: () => fire(context, () => data.toggleMyDay(t)),
                  icon: Icon(inPlan ? Icons.wb_sunny_rounded : Icons.wb_sunny_outlined),
                  label: FitText(context.tr(inPlan ? 'removeFromPlan' : 'addToPlan')),
                );
              }),
            ),
          ]),
        ],
        if (t.focusMinutes > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _InfoRow(
              icon: Icons.timer_rounded,
              text: context.tr('focusTotal', {'time': formatMinutes(context, t.focusMinutes)}),
            ),
          ),

        // Dijelovi zajedničkog zadatka
        if (shared && space != null) ...[
          SectionHeader(
            context.tr('parts'),
            trailing: Text(context.tr('partsProgress', {
              'done': '${TaskLogic.doneParts(t)}',
              'total': '${t.assigneeIds.length}',
            })),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: TaskLogic.progress(t), minHeight: 8),
          ),
          const SizedBox(height: 8),
          for (final id in t.assigneeIds)
            CheckboxListTile(
              value: t.parts[id]?.done == true,
              onChanged: id == uid ? (_) => TaskTile.toggle(context, t) : null,
              secondary: MemberAvatar(
                name: space.nameOf(id),
                radius: 18,
                done: t.parts[id]?.done == true,
              ),
              title: Text(space.nameOf(id) + (id == uid ? ' · ${context.tr('yourPart')}' : '')),
              subtitle: t.parts[id]?.doneAt != null
                  ? Text(formatDue(context, t.parts[id]!.doneAt!, true))
                  : null,
              contentPadding: EdgeInsets.zero,
            ),
        ] else if (t.assigneeIds.isNotEmpty && space != null && !space.isPersonal) ...[
          SectionHeader(context.tr('assignees')),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final id in t.assigneeIds)
              Chip(
                avatar: MemberAvatar(name: space.nameOf(id), radius: 11),
                label: Text(space.nameOf(id)),
              ),
          ]),
        ],

        // Kontrolna lista
        if (t.checklist.isNotEmpty) ...[
          SectionHeader(context.tr('checklist')),
          for (var i = 0; i < t.checklist.length; i++)
            CheckboxListTile(
              value: t.checklist[i].done,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(
                t.checklist[i].text,
                style: TextStyle(
                  decoration: t.checklist[i].done ? TextDecoration.lineThrough : null,
                ),
              ),
              onChanged: (canToggle || canEdit)
                  ? (v) {
                      final items = [...t.checklist];
                      items[i] = items[i].copyWith(done: v ?? false);
                      fire(context, () => context.read<AppData>().repo.setChecklist(t, items));
                    }
                  : null,
            ),
        ],

        // Linkovi
        if (t.links.isNotEmpty) ...[
          SectionHeader(context.tr('links')),
          for (final l in t.links)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.link),
              title: Text(l.title),
              subtitle: Text(l.url, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => _open(l.url),
            ),
        ],

        // Komentari
        SectionHeader(context.tr('comments')),
        StreamBuilder<List<Comment>>(
          stream: _commentStream,
          builder: (context, snap) {
            final list = snap.data ?? const <Comment>[];
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(context.tr('noComments'), style: tt.bodySmall),
              );
            }
            return Column(
              children: [
                for (final cm in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: MemberAvatar(name: cm.authorName, radius: 16),
                    title: Text(cm.authorName, style: tt.labelLarge),
                    subtitle: Text(cm.text),
                    trailing: cm.createdAt == null
                        ? null
                        : Text(formatDue(context, cm.createdAt!, true), style: tt.bodySmall),
                    onLongPress: (cm.authorId == uid || canEdit)
                        ? () async {
                            final ok = await confirm(context, '${context.tr('delete')}?',
                                okLabel: context.tr('delete'));
                            if (ok && context.mounted) {
                              fire(context,
                                  () => context.read<AppData>().repo.deleteComment(t, cm.id));
                            }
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

  Widget _commentInput(BuildContext context, TaskItem t) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _comment,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: context.tr('writeComment'),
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
        ]),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: c))),
      ]),
    );
  }
}

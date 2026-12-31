import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/quick_add_parser.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import 'app_icons.dart';
import 'helpers.dart';

/// Brzi unos zadatka jednom rečenicom. Prepoznati dijelovi se odmah vide
/// kao oznake ispod polja.
Future<void> showQuickAdd(
  BuildContext context, {
  String? projectId,
  String? sectionId,
  String? sprintId,
  TaskItem? parent,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Razmak za tastaturu se čita iz konteksta samog lista (ctx), inače list
    // ostane iza tastature.
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _QuickAddSheet(
        projectId: parent?.projectId ?? projectId,
        sectionId: parent?.sectionId ?? sectionId,
        sprintId: sprintId,
        parent: parent,
      ),
    ),
  );
}

class _QuickAddSheet extends StatefulWidget {
  const _QuickAddSheet({this.projectId, this.sectionId, this.sprintId, this.parent});

  final String? projectId;
  final String? sectionId;
  final String? sprintId;
  final TaskItem? parent;

  @override
  State<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<_QuickAddSheet> {
  final _ctrl = TextEditingController();
  String? _projectId;
  String? _sectionId;
  QuickAddResult? _r;

  @override
  void initState() {
    super.initState();
    _projectId = widget.projectId ?? context.read<AppData>().inbox?.id;
    _sectionId = widget.sectionId;
    _ctrl.addListener(
      () => setState(() {
        _r = _ctrl.text.trim().isEmpty ? null : QuickAddParser.parse(_ctrl.text, DateTime.now());
      }),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// Upisuje zadatak; [keepOpen] ostavlja list otvoren za sljedeći.
  void _submit({bool keepOpen = false}) {
    final r = _r;
    final data = context.read<AppData>();
    final project = _projectId == null ? null : data.projectById(_projectId!);
    if (r == null || project == null) return;
    var assignees = [data.uid];
    if (project.isShared && r.mentions.isNotEmpty) {
      final ids = QuickAddParser.mentionedIds(r.mentions.map((m) => '@$m').join(' '), project.memberNames);
      if (ids.isNotEmpty) assignees = ids;
    }
    final parent = widget.parent;
    final task = TaskItem(
      id: '',
      projectId: project.id,
      sectionId: project.sectionById(_sectionId)?.id,
      parentId: parent?.projectId == project.id ? parent?.id : null,
      sprintId: project.id == widget.projectId ? widget.sprintId : null,
      title: r.title,
      createdBy: data.uid,
      assigneeIds: assignees,
      dueDate: r.due,
      hasDueTime: r.hasTime,
      reminders: r.hasTime ? const [0] : const [],
      priority: r.priority ?? 1,
      tags: r.tags,
      recurrence: r.recurrence,
      repeatEvery: r.repeatEvery,
      repeatDays: r.repeatDays,
    );
    data.repo.createTask(task, data.displayName);
    final text = context.tr('added', {'title': r.title});
    if (keepOpen) {
      _ctrl.clear();
      showSnack(context, text);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: snackDuration, persist: false));
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final r = _r;
    final parent = widget.parent;
    final project = _projectId == null ? null : data.projectById(_projectId!);
    final chips = <Widget>[];
    if (r != null) {
      if (r.due != null) {
        chips.add(_Chip(icon: AppIcons.due, text: formatDue(context, r.due!, r.hasTime)));
      }
      if (r.recurrence != Recurrence.none) {
        chips.add(
          _Chip(
            icon: AppIcons.repeat,
            text: recurrenceLabel(context, r.recurrence, every: r.repeatEvery, days: r.repeatDays),
          ),
        );
      }
      if (r.priority != null) {
        chips.add(
          _Chip(
            icon: AppIcons.priority,
            text: priorityLabel(context, r.priority!),
            color: priorityColor(r.priority!, cs),
          ),
        );
      }
      for (final t in r.tags) {
        chips.add(_Chip(icon: AppIcons.tag, text: t));
      }
      for (final m in r.mentions) {
        chips.add(_Chip(icon: Icons.alternate_email_rounded, text: m));
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (parent != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(AppIcons.subtasks, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('subtaskOf', {'task': parent.title}),
                      style: tt.labelLarge?.copyWith(color: cs.primary),
                    ),
                  ),
                ],
              ),
            ),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(keepOpen: parent != null),
            style: tt.titleMedium,
            decoration: InputDecoration(
              hintText: context.tr(parent == null ? 'quickAddHint' : 'subtaskHint'),
              hintMaxLines: 2,
              prefixIcon: const Icon(Icons.add_task_rounded),
              suffixIcon: IconButton.filled(
                tooltip: context.tr('save'),
                onPressed: r == null ? null : () => _submit(keepOpen: parent != null),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: chips.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 10, left: 4),
                    child: Text(context.tr('quickAddTip'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Wrap(spacing: 8, runSpacing: 8, children: chips),
                  ),
          ),
          if (parent == null) ...[
            const SizedBox(height: 14),
            Text(context.tr('addTo'), style: tt.labelMedium),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final Project p in data.projects)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: p.emoji.isEmpty
                            ? Icon(p.isInbox ? AppIcons.inbox : AppIcons.project, size: 18)
                            : Text(p.emoji),
                        label: Text(projectName(context, p)),
                        selected: _projectId == p.id,
                        onSelected: (_) => setState(() {
                          _projectId = p.id;
                          _sectionId = null;
                        }),
                      ),
                    ),
                ],
              ),
            ),
            if (project != null && project.sections.isNotEmpty) ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in [null, ...project.sections])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: const Icon(AppIcons.section, size: 16),
                          label: Text(s?.name ?? context.tr('noSection')),
                          selected: project.sectionById(_sectionId)?.id == s?.id,
                          onSelected: (_) => setState(() => _sectionId = s?.id),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: c),
          const SizedBox(width: 6),
          Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c)),
        ],
      ),
    );
  }
}

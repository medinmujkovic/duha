import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/quick_add_parser.dart';
import '../models/space.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import 'helpers.dart';

/// Brzi unos zadatka jednom rečenicom. Prepoznati dijelovi se odmah vide
/// kao oznake ispod polja.
Future<void> showQuickAdd(BuildContext context, {String? spaceId, String? projectId, String? sprintId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _QuickAddSheet(spaceId: spaceId, projectId: projectId, sprintId: sprintId),
    ),
  );
}

class _QuickAddSheet extends StatefulWidget {
  const _QuickAddSheet({this.spaceId, this.projectId, this.sprintId});

  final String? spaceId;
  final String? projectId;
  final String? sprintId;

  @override
  State<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<_QuickAddSheet> {
  final _ctrl = TextEditingController();
  String? _spaceId;
  QuickAddResult? _r;

  @override
  void initState() {
    super.initState();
    _spaceId = widget.spaceId ?? context.read<AppData>().personal?.id;
    _ctrl.addListener(() => setState(() {
          _r = _ctrl.text.trim().isEmpty ? null : QuickAddParser.parse(_ctrl.text, DateTime.now());
        }));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final r = _r;
    final data = context.read<AppData>();
    final space = _spaceId == null ? null : data.spaceById(_spaceId!);
    if (r == null || space == null) return;
    var assignees = [data.uid];
    if (!space.isPersonal && r.mentions.isNotEmpty) {
      final ids = QuickAddParser.mentionedIds(r.mentions.map((m) => '@$m').join(' '), space.memberNames);
      if (ids.isNotEmpty) assignees = ids;
    }
    final task = TaskItem(
      id: '',
      spaceId: space.id,
      projectId: space.id == widget.spaceId ? widget.projectId : null,
      sprintId: space.id == widget.spaceId ? widget.sprintId : null,
      title: r.title,
      createdBy: data.uid,
      assigneeIds: assignees,
      dueDate: r.due,
      hasDueTime: r.hasTime,
      priority: r.priority ?? 1,
      tags: r.tags,
      recurrence: r.recurrence,
      repeatEvery: r.repeatEvery,
      repeatDays: r.repeatDays,
    );
    data.repo.createTask(task, data.displayName);
    final messenger = ScaffoldMessenger.of(context);
    final text = context.tr('added', {'title': r.title});
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final cs = Theme.of(context).colorScheme;
    final r = _r;
    final chips = <Widget>[];
    if (r != null) {
      if (r.due != null) {
        chips.add(_Chip(icon: Icons.event_rounded, text: formatDue(context, r.due!, r.hasTime)));
      }
      if (r.recurrence != Recurrence.none) {
        chips.add(_Chip(icon: Icons.repeat_rounded, text: recurrenceLabel(context, r.recurrence, every: r.repeatEvery, days: r.repeatDays)));
      }
      if (r.priority != null) {
        chips.add(_Chip(
            icon: Icons.flag_rounded,
            text: priorityLabel(context, r.priority!),
            color: priorityColor(r.priority!, cs)));
      }
      for (final t in r.tags) {
        chips.add(_Chip(icon: Icons.tag_rounded, text: t));
      }
      for (final m in r.mentions) {
        chips.add(_Chip(icon: Icons.alternate_email_rounded, text: m));
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            style: Theme.of(context).textTheme.titleMedium,
            decoration: InputDecoration(
              hintText: context.tr('quickAddHint'),
              prefixIcon: const Icon(Icons.add_task_rounded),
              suffixIcon: IconButton.filled(
                onPressed: r == null ? null : _submit,
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: chips.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 10, left: 4),
                    child: Text(context.tr('quickAddTip'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Wrap(spacing: 8, runSpacing: 8, children: chips),
                  ),
          ),
          const SizedBox(height: 14),
          Text(context.tr('addTo'), style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final Space s in data.spaces)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(s.isPersonal ? Icons.person_rounded : Icons.groups_rounded, size: 18),
                    label: Text(s.name),
                    selected: _spaceId == s.id,
                    onSelected: (_) => setState(() => _spaceId = s.id),
                  ),
                ),
            ]),
          ),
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
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: c),
        const SizedBox(width: 6),
        Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c)),
      ]),
    );
  }
}

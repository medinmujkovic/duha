import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/sprint.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/habit_widgets.dart';
import '../ui/helpers.dart';

/// Pravljenje novog ili uređivanje postojećeg zadatka.
class TaskEditorScreen extends StatefulWidget {
  const TaskEditorScreen({super.key, this.spaceId, this.projectId, this.task, this.initialDue});

  final String? spaceId;
  final String? projectId;
  final TaskItem? task;
  final DateTime? initialDue;

  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _tags;

  String? _spaceId;
  String? _projectId;
  String? _sprintId;
  TaskType _type = TaskType.single;
  List<String> _assignees = [];
  DateTime? _due;
  bool _hasTime = false;
  int _priority = 1;
  Recurrence _recurrence = Recurrence.none;
  int _every = 2;
  List<int> _repeatDays = const [];
  List<ChecklistItem> _checklist = [];
  List<TaskLink> _links = [];

  bool get _editing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    final data = context.read<AppData>();
    _title = TextEditingController(text: t?.title ?? '');
    _desc = TextEditingController(text: t?.description ?? '');
    _tags = TextEditingController(text: t?.tags.join(', ') ?? '');
    if (t != null) {
      _spaceId = t.spaceId;
      _projectId = t.projectId;
      _sprintId = t.sprintId;
      _type = t.type;
      _assignees = [...t.assigneeIds];
      _due = t.dueDate;
      _hasTime = t.hasDueTime;
      _priority = t.priority;
      _recurrence = t.recurrence;
      _every = t.repeatEvery < 2 ? 2 : t.repeatEvery;
      _repeatDays = [...t.repeatDays];
      _checklist = [...t.checklist];
      _links = [...t.links];
    } else {
      _spaceId = widget.spaceId ?? data.personal?.id;
      _projectId = widget.projectId;
      final d = widget.initialDue;
      _due = d == null ? null : DateTime(d.year, d.month, d.day);
      _assignees = [data.uid];
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (d == null) return;
    setState(() {
      final old = _due;
      _due = _hasTime && old != null
          ? DateTime(d.year, d.month, d.day, old.hour, old.minute)
          : DateTime(d.year, d.month, d.day);
    });
  }

  Future<void> _pickTime() async {
    final base = _due ?? DateTime.now();
    final t = await showTimePicker(
      context: context,
      initialTime: _hasTime ? TimeOfDay.fromDateTime(base) : const TimeOfDay(hour: 9, minute: 0),
    );
    if (t == null) return;
    setState(() {
      _due = DateTime(base.year, base.month, base.day, t.hour, t.minute);
      _hasTime = true;
    });
  }

  Future<void> _addLink() async {
    final title = TextEditingController();
    final url = TextEditingController(text: 'https://');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('addLink')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, decoration: InputDecoration(labelText: ctx.tr('linkTitle'))),
          const SizedBox(height: 12),
          TextField(
            controller: url,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: ctx.tr('linkUrl')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('save'))),
        ],
      ),
    );
    final u = url.text.trim();
    if (ok == true && u.length > 8 && Uri.tryParse(u) != null) {
      setState(() => _links = [
            ..._links,
            TaskLink(title: title.text.trim().isEmpty ? u : title.text.trim(), url: u),
          ]);
    }
    title.dispose();
    url.dispose();
  }

  Future<void> _addChecklistItem() async {
    final text = await promptText(context, title: context.tr('addItem'), label: context.tr('title'));
    if (text == null || text.isEmpty) return;
    setState(() => _checklist = [..._checklist, ChecklistItem(text: text)]);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final data = context.read<AppData>();
    final space = _spaceId == null ? null : data.spaceById(_spaceId!);
    if (space == null) return;

    final type = space.isPersonal ? TaskType.single : _type;
    var assignees = space.isPersonal ? [data.uid] : _assignees.where(space.memberIds.contains).toList();
    if (type == TaskType.shared && assignees.isEmpty) {
      showSnack(context, context.tr('needAssignees'));
      return;
    }
    if (type == TaskType.anyone && assignees.length == space.memberIds.length) assignees = [];

    final oldParts = widget.task?.parts ?? const <String, TaskPart>{};
    final parts = type == TaskType.shared
        ? {for (final id in assignees) id: oldParts[id] ?? const TaskPart()}
        : <String, TaskPart>{};
    final tags = _tags.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().toList();

    final base = widget.task ?? TaskItem(id: '', spaceId: space.id, title: '', createdBy: data.uid);
    final task = base.copyWith(
      title: _title.text.trim(),
      description: _desc.text.trim(),
      projectId: _projectId,
      clearProject: _projectId == null,
      sprintId: _sprintId,
      clearSprint: _sprintId == null,
      type: type,
      assigneeIds: assignees,
      parts: parts,
      priority: _priority,
      dueDate: _due,
      clearDueDate: _due == null,
      hasDueTime: _due != null && _hasTime,
      tags: tags,
      checklist: _checklist,
      links: _links,
      recurrence: _due == null ? Recurrence.none : _recurrence,
      repeatEvery: _recurrence == Recurrence.interval ? _every : 1,
      repeatDays: _recurrence == Recurrence.days ? ([..._repeatDays]..sort()) : const [],
    );

    if (_editing) {
      fire(context, () => data.repo.updateTask(widget.task!, task));
    } else {
      data.repo.createTask(task, data.displayName);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final space = _spaceId == null ? null : data.spaceById(_spaceId!);
    final isGroup = space != null && !space.isPersonal;
    final projects = space == null ? const [] : data.projectsIn(space.id);
    final validProject = projects.any((p) => p.id == _projectId) ? _projectId : null;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(_editing ? 'editTask' : 'newTask')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: Text(context.tr('save'))),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: !_editing,
                  textCapitalization: TextCapitalization.sentences,
                  style: tt.titleMedium,
                  decoration: InputDecoration(labelText: context.tr('title')),
                  validator: (v) => (v ?? '').trim().isEmpty ? context.tr('errRequired') : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _desc,
                  minLines: 2,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: context.tr('description')),
                ),
                if (!_editing) ...[
                  SectionHeader(context.tr('space')),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final s in data.spaces)
                      ChoiceChip(
                        avatar: Icon(s.isPersonal ? Icons.person_rounded : Icons.groups_rounded, size: 18),
                        label: Text(s.name),
                        selected: _spaceId == s.id,
                        onSelected: (_) => setState(() {
                          _spaceId = s.id;
                          _projectId = null;
                          _sprintId = null;
                          _assignees = [data.uid];
                          _type = TaskType.single;
                        }),
                      ),
                  ]),
                ],
                if (projects.isNotEmpty) ...[
                  SectionHeader(context.tr('project')),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ChoiceChip(
                      label: Text(context.tr('noProject')),
                      selected: validProject == null,
                      onSelected: (_) => setState(() => _projectId = null),
                    ),
                    for (final p in projects)
                      ChoiceChip(
                        avatar: CircleAvatar(backgroundColor: Color(p.colorValue), radius: 5),
                        label: Text(p.name),
                        selected: validProject == p.id,
                        onSelected: (_) => setState(() => _projectId = p.id),
                      ),
                  ]),
                ],
                if (space != null) _SprintPicker(
                  key: ValueKey('sp${space.id}'),
                  spaceId: space.id,
                  value: _sprintId,
                  onChanged: (v) => setState(() => _sprintId = v),
                ),
                if (isGroup) ...[
                  SectionHeader(context.tr('typeQuestion')),
                  _TypePicker(value: _type, onChanged: (v) => setState(() => _type = v)),
                  SectionHeader(context.tr('assignees')),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    for (final id in space.memberIds)
                      FilterChip(
                        avatar: MemberAvatar(name: space.nameOf(id), radius: 11),
                        label: Text(id == data.uid ? context.tr('assignMe') : space.nameOf(id)),
                        selected: _assignees.contains(id),
                        showCheckmark: false,
                        onSelected: (sel) => setState(() => _assignees =
                            sel ? [..._assignees, id] : _assignees.where((x) => x != id).toList()),
                      ),
                  ]),
                ],
                SectionHeader(context.tr('dueDate')),
                Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  ActionChip(
                    avatar: const Icon(Icons.event_rounded, size: 18),
                    label: Text(_due == null ? context.tr('noDueDate') : formatDue(context, _due!, _hasTime)),
                    onPressed: _pickDate,
                  ),
                  if (_due != null)
                    ActionChip(
                      avatar: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text(context.tr('addTime')),
                      onPressed: _pickTime,
                    ),
                  if (_due != null)
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() {
                        _due = null;
                        _hasTime = false;
                        _recurrence = Recurrence.none;
                      }),
                    ),
                ]),
                if (_due != null) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    for (final r in Recurrence.values)
                      ChoiceChip(
                        avatar: r == Recurrence.none ? null : const Icon(Icons.repeat_rounded, size: 16),
                        label: Text(switch (r) {
                          Recurrence.days => context.tr('repeatChooseDays'),
                          Recurrence.interval => context.tr('repeatInterval'),
                          _ => recurrenceLabel(context, r),
                        }),
                        selected: _recurrence == r,
                        onSelected: (_) => setState(() {
                          _recurrence = r;
                          if (r == Recurrence.days && _repeatDays.isEmpty) _repeatDays = [_due!.weekday];
                        }),
                      ),
                  ]),
                  // Dodatni izbor za "izabrane dane" i "svakih N dana".
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topLeft,
                    child: switch (_recurrence) {
                      Recurrence.days => Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Wrap(spacing: 6, runSpacing: 6, children: [
                            for (var d = 1; d <= 7; d++)
                              FilterChip(
                                showCheckmark: false,
                                label: Text(context.tr(weekdayKeys[d - 1])),
                                selected: _repeatDays.contains(d),
                                onSelected: (sel) => setState(() {
                                  final next = {..._repeatDays};
                                  sel ? next.add(d) : next.remove(d);
                                  if (next.isNotEmpty) _repeatDays = next.toList()..sort();
                                }),
                              ),
                          ]),
                        ),
                      Recurrence.interval => Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(children: [
                            Text(context.tr('repeatDaysCount')),
                            const Spacer(),
                            IconButton.filledTonal(
                              onPressed: _every > 2 ? () => setState(() => _every--) : null,
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            SizedBox(
                              width: 44,
                              child: Text('$_every',
                                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                            ),
                            IconButton.filledTonal(
                              onPressed: _every < 60 ? () => setState(() => _every++) : null,
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ]),
                        ),
                      _ => const SizedBox(width: double.infinity),
                    },
                  ),
                ],
                SectionHeader(context.tr('priority')),
                // Čipovi umjesto segmenata: natpisi se ne lome ni na uskom ekranu.
                Wrap(spacing: 8, runSpacing: 6, children: [
                  for (var p = 0; p < 4; p++)
                    ChoiceChip(
                      avatar: Icon(Icons.flag_rounded, size: 16, color: priorityColor(p, Theme.of(context).colorScheme)),
                      label: Text(priorityLabel(context, p)),
                      selected: _priority == p,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _priority = p),
                    ),
                ]),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _tags,
                  decoration: InputDecoration(
                    labelText: context.tr('tags'),
                    helperText: context.tr('tagsHint'),
                    prefixIcon: const Icon(Icons.tag_rounded),
                  ),
                ),
                SectionHeader(
                  context.tr('checklist'),
                  trailing: IconButton(icon: const Icon(Icons.add_rounded), onPressed: _addChecklistItem),
                ),
                for (var i = 0; i < _checklist.length; i++)
                  CheckboxListTile(
                    value: _checklist[i].done,
                    onChanged: (v) => setState(() {
                      _checklist = [..._checklist];
                      _checklist[i] = _checklist[i].copyWith(done: v ?? false);
                    }),
                    title: Text(_checklist[i].text),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    secondary: IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _checklist = [..._checklist]..removeAt(i)),
                    ),
                  ),
                SectionHeader(
                  context.tr('links'),
                  trailing: IconButton(icon: const Icon(Icons.add_link_rounded), onPressed: _addLink),
                ),
                if (_links.isEmpty) Text(context.tr('linksHint'), style: tt.bodySmall),
                for (var i = 0; i < _links.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link_rounded),
                    title: Text(_links[i].title),
                    subtitle: Text(_links[i].url, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _links = [..._links]..removeAt(i)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SprintPicker extends StatefulWidget {
  const _SprintPicker({super.key, required this.spaceId, required this.value, required this.onChanged});

  final String spaceId;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  State<_SprintPicker> createState() => _SprintPickerState();
}

class _SprintPickerState extends State<_SprintPicker> {
  late final Stream<List<Sprint>> _stream = context.read<AppData>().repo.streamSprints(widget.spaceId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Sprint>>(
      stream: _stream,
      builder: (context, snap) {
        final sprints = (snap.data ?? const <Sprint>[]).where((s) => s.status != SprintStatus.done).toList();
        if (sprints.isEmpty) return const SizedBox.shrink();
        final valid = sprints.any((s) => s.id == widget.value) ? widget.value : null;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader(context.tr('sprint')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(
              label: Text(context.tr('noSprint')),
              selected: valid == null,
              onSelected: (_) => widget.onChanged(null),
            ),
            for (final s in sprints)
              ChoiceChip(
                avatar: Icon(s.status == SprintStatus.active ? Icons.play_arrow_rounded : Icons.schedule_rounded, size: 16),
                label: Text(s.name),
                selected: valid == s.id,
                onSelected: (_) => widget.onChanged(s.id),
              ),
          ]),
        ]);
      },
    );
  }
}

/// Tri jasne mogućnosti za zadatak u grupi, s ikonom i objašnjenjem.
class _TypePicker extends StatelessWidget {
  const _TypePicker({required this.value, required this.onChanged});

  final TaskType value;
  final ValueChanged<TaskType> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(children: [
      for (final t in TaskType.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: t == value ? cs.primaryContainer : cs.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: t == value ? cs.primary : Colors.transparent, width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onChanged(t),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(
                    switch (t) {
                      TaskType.single => Icons.person_rounded,
                      TaskType.shared => Icons.diversity_3_rounded,
                      TaskType.anyone => Icons.front_hand_rounded,
                    },
                    color: t == value ? cs.primary : cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(typeLabel(context, t), style: tt.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        context.tr(switch (t) {
                          TaskType.single => 'typeSingleHint',
                          TaskType.shared => 'typeSharedHint',
                          TaskType.anyone => 'typeAnyoneHint',
                        }),
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ]),
                  ),
                  AnimatedOpacity(
                    opacity: t == value ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(Icons.check_circle_rounded, color: cs.primary),
                  ),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

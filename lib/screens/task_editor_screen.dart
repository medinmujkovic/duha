import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/project.dart';
import '../models/sprint.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/app_icons.dart';
import '../ui/helpers.dart';
import '../ui/schedule_sheet.dart';
import 'project_fields_screen.dart';

/// Ponuđeni podsjetnici (minuta prije roka).

/// Ponuđene procjene trajanja (minuta).
const estimateChoices = [15, 30, 45, 60, 90, 120, 180, 240, 480];

/// Pravljenje novog ili uređivanje postojećeg zadatka. Svako svojstvo je
/// jedan red s ikonom; dodir otvara izbor.
class TaskEditorScreen extends StatefulWidget {
  const TaskEditorScreen({super.key, this.projectId, this.sectionId, this.parent, this.task, this.initialDue});

  final String? projectId;
  final String? sectionId;
  final TaskItem? parent;
  final TaskItem? task;
  final DateTime? initialDue;

  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _desc;

  String? _projectId;
  String? _sectionId;
  String? _parentId;
  String? _sprintId;
  TaskType _type = TaskType.single;
  List<String> _assignees = [];
  DateTime? _due;
  bool _hasTime = false;
  DateTime? _end;
  List<int> _reminders = [];
  int _estimate = 0;
  int _priority = 1;
  Recurrence _recurrence = Recurrence.none;
  int _every = 2;
  List<int> _repeatDays = const [];
  List<String> _tags = [];
  List<String> _blockedBy = [];
  Map<String, Object?> _custom = {};
  List<TaskLink> _links = [];

  bool get _editing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    final data = context.read<AppData>();
    _title = TextEditingController(text: t?.title ?? '');
    _desc = TextEditingController(text: t?.description ?? '');
    if (t != null) {
      _projectId = t.projectId;
      _sectionId = t.sectionId;
      _parentId = t.parentId;
      _sprintId = t.sprintId;
      _type = t.type;
      _assignees = [...t.assigneeIds];
      _due = t.dueDate;
      _hasTime = t.hasDueTime;
      _end = t.endDate;
      _reminders = [...t.reminders];
      _estimate = t.estimateMinutes;
      _priority = t.priority;
      _recurrence = t.recurrence;
      _every = t.repeatEvery < 2 ? 2 : t.repeatEvery;
      _repeatDays = [...t.repeatDays];
      _tags = [...t.tags];
      _blockedBy = [...t.blockedBy];
      _custom = {...t.custom};
      _links = [...t.links];
    } else {
      final parent = widget.parent;
      _projectId = parent?.projectId ?? widget.projectId ?? data.inbox?.id;
      _sectionId = parent?.sectionId ?? widget.sectionId;
      _parentId = parent?.id;
      final d = widget.initialDue;
      _due = d == null ? null : DateTime(d.year, d.month, d.day);
      _assignees = [data.uid];
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  // ---------- Izbori ----------

  Schedule get _schedule => Schedule(
    due: _due,
    hasTime: _hasTime,
    end: _end,
    recurrence: _recurrence,
    every: _every,
    repeatDays: _repeatDays,
    reminders: _reminders,
  );

  Future<void> _pickSchedule() async {
    final s = await showScheduleSheet(context, _schedule);
    if (s == null || !mounted) return;
    setState(() {
      _due = s.due;
      _hasTime = s.due != null && s.hasTime;
      _end = s.due == null ? null : s.end;
      _recurrence = s.due == null ? Recurrence.none : s.recurrence;
      _every = s.every;
      _repeatDays = s.repeatDays;
      _reminders = s.due == null ? [] : [...s.reminders];
    });
  }

  Future<void> _pickMany<T>({
    required String title,
    required List<T> options,
    required List<T> selected,
    required String Function(T) label,
    required ValueChanged<List<T>> onChanged,
    bool single = false,
    Widget? footer,
  }) async {
    var sel = [...selected];
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 24 + MediaQuery.viewInsetsOf(ctx).bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final o in options)
                      FilterChip(
                        label: Text(label(o)),
                        selected: sel.contains(o),
                        onSelected: (v) {
                          setSheet(() {
                            if (single) {
                              sel = v ? [o] : [];
                            } else {
                              v ? sel.add(o) : sel.remove(o);
                            }
                          });
                          setState(() => onChanged([...sel]));
                        },
                      ),
                  ],
                ),
                ?footer,
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('done'))),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickTags() async {
    final data = context.read<AppData>();
    final all = {...data.allTags, ..._tags}.toList()..sort();
    final ctrl = TextEditingController();
    await _pickMany<String>(
      title: context.tr('tags'),
      options: all,
      selected: _tags,
      label: (t) {
        final s = data.tagStyle(t);
        return s != null && s.emoji.isNotEmpty ? '${s.emoji} $t' : t;
      },
      onChanged: (v) => _tags = v,
      footer: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: TextField(
          controller: ctrl,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(labelText: context.tr('newTag'), prefixIcon: const Icon(AppIcons.tag)),
          onSubmitted: (v) {
            final tag = v.trim().replaceAll('#', '');
            if (tag.isEmpty) return;
            setState(() => _tags = {..._tags, tag}.toList());
            Navigator.pop(context);
          },
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _addLink() async {
    final title = TextEditingController();
    final url = TextEditingController(text: 'https://');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('addLink')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: InputDecoration(labelText: ctx.tr('linkTitle')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: url,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: ctx.tr('linkUrl')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('save'))),
        ],
      ),
    );
    final u = url.text.trim();
    final parsed = Uri.tryParse(u);
    if (ok == true &&
        parsed != null &&
        (parsed.scheme == 'http' || parsed.scheme == 'https') &&
        parsed.host.isNotEmpty) {
      setState(() => _links = [..._links, TaskLink(title: title.text.trim().isEmpty ? u : title.text.trim(), url: u)]);
    } else if (ok == true && mounted) {
      showSnack(context, context.tr('badLink'));
    }
    title.dispose();
    url.dispose();
  }

  /// Ubacuje novu stavku za štikliranje na kraj opisa.
  void _addCheckbox() {
    final text = _desc.text;
    final prefix = text.isEmpty || text.endsWith('\n') ? '' : '\n';
    _desc.text = '$text$prefix[ ] ';
    _desc.selection = TextSelection.collapsed(offset: _desc.text.length);
  }

  // ---------- Spremanje ----------

  void _save() {
    if (!_form.currentState!.validate()) return;
    final data = context.read<AppData>();
    final p = _projectId == null ? null : data.projectById(_projectId!);
    if (p == null) return;

    final type = p.isShared ? _type : TaskType.single;
    var assignees = p.isShared ? _assignees.where(p.memberIds.contains).toList() : [data.uid];
    if (type == TaskType.shared && assignees.isEmpty) {
      showSnack(context, context.tr('needAssignees'));
      return;
    }
    if (type == TaskType.anyone && assignees.length == p.memberIds.length) assignees = [];

    final oldParts = widget.task?.parts ?? const <String, TaskPart>{};
    final parts = type == TaskType.shared
        ? {for (final id in assignees) id: oldParts[id] ?? const TaskPart()}
        : <String, TaskPart>{};
    final hasDue = _due != null;

    final base = widget.task ?? TaskItem(id: '', projectId: p.id, title: '', createdBy: data.uid);
    final task = base.copyWith(
      title: _title.text.trim(),
      description: _desc.text.trimRight(),
      sectionId: p.sectionById(_sectionId)?.id,
      clearSection: p.sectionById(_sectionId) == null,
      parentId: _parentId,
      clearParent: _parentId == null,
      sprintId: _sprintId,
      clearSprint: _sprintId == null,
      type: type,
      assigneeIds: assignees,
      parts: parts,
      priority: _priority,
      dueDate: _due,
      clearDueDate: !hasDue,
      hasDueTime: hasDue && _hasTime,
      endDate: hasDue ? _end : null,
      clearEndDate: !hasDue || _end == null,
      reminders: hasDue ? ([..._reminders]..sort()) : const [],
      estimateMinutes: _estimate,
      tags: _tags,
      links: _links,
      recurrence: hasDue ? _recurrence : Recurrence.none,
      repeatEvery: _recurrence == Recurrence.interval ? _every : 1,
      repeatDays: _recurrence == Recurrence.days ? ([..._repeatDays]..sort()) : const [],
      blockedBy: _blockedBy.where((id) => id != base.id).toList(),
      custom: {
        for (final f in p.fields)
          if (_custom[f.id] != null) f.id: _custom[f.id],
      },
    );

    if (_editing) {
      fire(context, () => data.repo.updateTask(widget.task!, task));
    } else {
      data.createTask(task);
    }
    Navigator.of(context).pop();
  }

  // ---------- Prikaz ----------

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final p = _projectId == null ? null : data.projectById(_projectId!);
    final parent = _parentId == null || p == null ? null : data.tree.byId(p.id, _parentId!);
    final section = p?.sectionById(_sectionId);
    final candidates = p == null
        ? const <TaskItem>[]
        : data.openIn(p.id).where((t) => t.id != widget.task?.id && t.id != _parentId).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(_editing ? 'editTask' : (parent != null ? 'newSubtask' : 'newTask'))),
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
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 48),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        minLines: 3,
                        maxLines: 12,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: context.tr('description'),
                          helperText: context.tr('descriptionHint'),
                          helperMaxLines: 3,
                          alignLabelWithHint: true,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _addCheckbox,
                          icon: const Icon(Icons.check_box_outlined),
                          label: Text(context.tr('addCheckbox')),
                        ),
                      ),
                    ],
                  ),
                ),

                // Gdje
                SectionHeader(context.tr('where')),
                if (!_editing && parent == null)
                  _Row(
                    icon: AppIcons.project,
                    title: context.tr('project'),
                    value: p == null ? '' : projectName(context, p),
                    leading: p == null ? null : ProjectBadge(project: p, size: 28),
                    onTap: () => _pickMany<Project>(
                      title: context.tr('project'),
                      options: data.projects,
                      selected: [?p],
                      single: true,
                      label: (x) => '${x.emoji.isEmpty ? '' : '${x.emoji} '}${projectName(context, x)}',
                      onChanged: (v) {
                        if (v.isEmpty) return;
                        _projectId = v.first.id;
                        _sectionId = null;
                        _sprintId = null;
                        _blockedBy = [];
                        _assignees = [data.uid];
                        _type = TaskType.single;
                      },
                    ),
                  ),
                if (parent != null)
                  _Row(icon: AppIcons.subtasks, title: context.tr('subtaskOfLabel'), value: parent.title),
                if (p != null && p.sections.isNotEmpty)
                  _Row(
                    icon: AppIcons.section,
                    title: context.tr('section'),
                    value: section?.name ?? context.tr('noSection'),
                    onTap: () => _pickMany<Section>(
                      title: context.tr('section'),
                      options: p.sections,
                      selected: [?section],
                      single: true,
                      label: (s) => s.name,
                      onChanged: (v) => _sectionId = v.isEmpty ? null : v.first.id,
                    ),
                  ),
                if (p != null)
                  _SprintRow(
                    key: ValueKey('sp${p.id}'),
                    projectId: p.id,
                    value: _sprintId,
                    onChanged: (v) => setState(() => _sprintId = v),
                  ),

                // Kada
                SectionHeader(context.tr('when')),
                _Row(
                  icon: AppIcons.due,
                  title: context.tr('schedule'),
                  value: _schedule.label(context),
                  color: _due == null ? null : cs.primary,
                  onTap: _pickSchedule,
                  trailing: _due == null
                      ? null
                      : IconButton(
                          tooltip: context.tr('clear'),
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() {
                            _due = null;
                            _end = null;
                            _hasTime = false;
                            _reminders = [];
                            _recurrence = Recurrence.none;
                          }),
                        ),
                ),
                if (_due != null && _reminders.isNotEmpty)
                  _Row(
                    icon: AppIcons.reminder,
                    title: context.tr('reminders'),
                    value: ([..._reminders]..sort()).map((r) => reminderLabel(context, r)).join(', '),
                    onTap: _pickSchedule,
                  ),
                _Row(
                  icon: AppIcons.estimate,
                  title: context.tr('estimate'),
                  value: _estimate == 0 ? context.tr('noEstimate') : estimateLabel(context, _estimate),
                  onTap: () => _pickMany<int>(
                    title: context.tr('estimate'),
                    options: estimateChoices,
                    selected: [if (_estimate > 0) _estimate],
                    single: true,
                    label: (m) => estimateLabel(context, m),
                    onChanged: (v) => _estimate = v.isEmpty ? 0 : v.first,
                  ),
                ),

                // Kako
                SectionHeader(context.tr('details')),
                Padding(
                  padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var pr = 3; pr >= 0; pr--)
                        ChoiceChip(
                          avatar: Icon(AppIcons.priority, size: 16, color: priorityColor(pr, cs)),
                          label: Text(priorityLabel(context, pr)),
                          selected: _priority == pr,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _priority = pr),
                        ),
                    ],
                  ),
                ),
                _Row(
                  icon: AppIcons.tag,
                  title: context.tr('tags'),
                  value: _tags.isEmpty ? context.tr('noTags') : _tags.join(', '),
                  onTap: _pickTags,
                ),
                if (candidates.isNotEmpty)
                  _Row(
                    icon: AppIcons.dependency,
                    title: context.tr('waitsFor'),
                    value: _blockedBy.isEmpty
                        ? context.tr('noDependency')
                        : candidates.where((t) => _blockedBy.contains(t.id)).map((t) => t.title).join(', '),
                    onTap: () => _pickMany<String>(
                      title: context.tr('waitsFor'),
                      options: candidates.map((t) => t.id).toList(),
                      selected: _blockedBy,
                      label: (id) => candidates.firstWhere((t) => t.id == id).title,
                      onChanged: (v) => _blockedBy = v,
                    ),
                  ),
                _Row(
                  icon: AppIcons.link,
                  title: context.tr('links'),
                  value: _links.isEmpty ? context.tr('linksHint') : _links.map((l) => l.title).join(', '),
                  onTap: _addLink,
                ),
                for (var i = 0; i < _links.length; i++)
                  ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(56, 0, 8, 0),
                    title: Text(_links[i].title),
                    subtitle: Text(_links[i].url),
                    trailing: IconButton(
                      tooltip: context.tr('delete'),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _links = [..._links]..removeAt(i)),
                    ),
                  ),

                // Ko (samo u podijeljenom projektu)
                if (p != null && p.isShared) ...[
                  SectionHeader(context.tr('who')),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TypePicker(value: _type, onChanged: (v) => setState(() => _type = v)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final id in p.memberIds)
                              FilterChip(
                                avatar: MemberAvatar(name: p.nameOf(id), radius: 11),
                                label: Text(id == data.uid ? context.tr('assignMe') : p.nameOf(id)),
                                selected: _assignees.contains(id),
                                showCheckmark: false,
                                onSelected: (sel) => setState(
                                  () => _assignees = sel
                                      ? [..._assignees, id]
                                      : _assignees.where((x) => x != id).toList(),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                // Vlastita polja projekta
                if (p != null && p.fields.isNotEmpty) ...[
                  SectionHeader(context.tr('customFields')),
                  for (final f in p.fields) _fieldInput(f),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fieldInput(CustomField f) {
    final value = _custom[f.id];
    if (f.type == FieldType.select) {
      return _Row(
        icon: fieldTypeIcon(f.type),
        title: f.name,
        value: value?.toString() ?? context.tr('notSet'),
        onTap: () => _pickMany<String>(
          title: f.name,
          options: f.options,
          selected: [if (value != null) value.toString()],
          single: true,
          label: (o) => o,
          onChanged: (v) => _custom[f.id] = v.isEmpty ? null : v.first,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 8),
      child: TextFormField(
        initialValue: value?.toString() ?? '',
        keyboardType: f.type == FieldType.number ? const TextInputType.numberWithOptions(decimal: true) : null,
        decoration: InputDecoration(labelText: f.name, prefixIcon: Icon(fieldTypeIcon(f.type))),
        validator: (v) {
          final s = (v ?? '').trim();
          if (f.type == FieldType.number && s.isNotEmpty && num.tryParse(s.replaceAll(',', '.')) == null) {
            return context.tr('notANumber');
          }
          return null;
        },
        onChanged: (v) {
          final s = v.trim();
          _custom[f.id] = s.isEmpty
              ? null
              : (f.type == FieldType.number ? (num.tryParse(s.replaceAll(',', '.')) ?? s) : s);
        },
      ),
    );
  }
}

/// Jedan red svojstva: ikona, naziv, vrijednost.
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
    this.trailing,
    this.color,
    this.leading,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? color;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(pagePadding, 0, 8, 0),
      leading: leading ?? Icon(icon, color: color ?? cs.onSurfaceVariant),
      title: Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
      subtitle: Text(value, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: color ?? cs.onSurface)),
      trailing: trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right_rounded)),
      onTap: onTap,
    );
  }
}

class _SprintRow extends StatefulWidget {
  const _SprintRow({super.key, required this.projectId, required this.value, required this.onChanged});

  final String projectId;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  State<_SprintRow> createState() => _SprintRowState();
}

class _SprintRowState extends State<_SprintRow> {
  late final Stream<List<Sprint>> _stream = context.read<AppData>().repo.streamSprints(widget.projectId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Sprint>>(
      stream: _stream,
      builder: (context, snap) {
        final sprints = (snap.data ?? const <Sprint>[]).where((s) => s.status != SprintStatus.done).toList();
        if (sprints.isEmpty) return const SizedBox.shrink();
        final current = sprints.where((s) => s.id == widget.value).firstOrNull;
        return _Row(
          icon: AppIcons.sprint,
          title: context.tr('sprint'),
          value: current?.name ?? context.tr('noSprint'),
          onTap: () async {
            final picked = await showModalBottomSheet<String>(
              context: context,
              useSafeArea: true,
              showDragHandle: true,
              builder: (ctx) => ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  for (final s in [null, ...sprints])
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
                      leading: Icon(s == null ? Icons.inventory_2_outlined : AppIcons.sprint),
                      title: Text(s?.name ?? ctx.tr('noSprint')),
                      trailing: s?.id == widget.value ? const Icon(Icons.check_rounded) : null,
                      onTap: () => Navigator.pop(ctx, s?.id ?? ''),
                    ),
                ],
              ),
            );
            if (picked != null) widget.onChanged(picked.isEmpty ? null : picked);
          },
        );
      },
    );
  }
}

/// Tri jasne mogućnosti za zadatak u podijeljenom projektu.
class _TypePicker extends StatelessWidget {
  const _TypePicker({required this.value, required this.onChanged});

  final TaskType value;
  final ValueChanged<TaskType> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      children: [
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
                  child: Row(
                    children: [
                      Icon(switch (t) {
                        TaskType.single => Icons.person_rounded,
                        TaskType.shared => AppIcons.shared,
                        TaskType.anyone => Icons.front_hand_rounded,
                      }, color: t == value ? cs.primary : cs.onSurfaceVariant),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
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
                          ],
                        ),
                      ),
                      AnimatedOpacity(
                        opacity: t == value ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(Icons.check_circle_rounded, color: cs.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/quick_add_parser.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../services/settings_controller.dart';
import 'app_icons.dart';
import 'helpers.dart';
import 'schedule_sheet.dart';

/// Brzi unos zadatka. Prepoznati dijelovi (datum, vrijeme, #oznaka, !prioritet)
/// boje se u samom polju, a ispod se vidi tačan naslov i svaka postavka
/// posebno. Svaku postavku je moguće ukloniti (ostaje u naslovu) ili dodati
/// ručno dugmadima, bez pisanja.
Future<void> showQuickAdd(
  BuildContext context, {
  String? projectId,
  String? sectionId,
  String? sprintId,
  TaskItem? parent,
  DateTime? initialDue,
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
        initialDue: initialDue,
      ),
    ),
  );
}

/// Polje koje boji prepoznate dijelove teksta.
class _HighlightController extends TextEditingController {
  List<QuickAddSpan> spans = const [];
  Color Function(QuickToken kind)? colorOf;

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final valid = spans.where((s) => s.end <= text.length).toList();
    final colorFor = colorOf;
    if (valid.isEmpty ||
        colorFor == null ||
        (withComposing && value.composing.isValid && !value.composing.isCollapsed)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final children = <TextSpan>[];
    var at = 0;
    for (final s in valid) {
      if (s.start < at) continue;
      if (s.start > at) children.add(TextSpan(text: text.substring(at, s.start)));
      final c = colorFor(s.kind);
      children.add(
        TextSpan(
          text: text.substring(s.start, s.end),
          style: TextStyle(color: c, backgroundColor: c.withValues(alpha: 0.14), fontWeight: FontWeight.w600),
        ),
      );
      at = s.end;
    }
    if (at < text.length) children.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: children);
  }
}

class _QuickAddSheet extends StatefulWidget {
  const _QuickAddSheet({this.projectId, this.sectionId, this.sprintId, this.parent, this.initialDue});

  final String? projectId;
  final String? sectionId;
  final String? sprintId;
  final TaskItem? parent;
  final DateTime? initialDue;

  @override
  State<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<_QuickAddSheet> {
  final _ctrl = _HighlightController();
  final _focus = FocusNode();
  String? _projectId;
  String? _sectionId;
  QuickAddResult? _r;

  /// Dijelovi teksta koje korisnik želi zadržati u naslovu.
  final Set<String> _ignore = {};

  /// Ručno izabrane postavke imaju prednost nad prepoznatim.
  Schedule? _schedule;

  /// Rok kad u tekstu nema datuma (npr. dodavanje sa ekrana Danas).
  Schedule? _default;
  int? _priority;
  final List<String> _tags = [];

  @override
  void initState() {
    super.initState();
    final data = context.read<AppData>();
    String? preferred;
    try {
      preferred = context.read<SettingsController>().defaultProjectId;
    } on ProviderNotFoundException {
      preferred = null;
    }
    _projectId = widget.projectId ?? data.projectById(preferred ?? '')?.id ?? data.inbox?.id;
    _sectionId = widget.sectionId;
    final d = widget.initialDue;
    if (d != null) {
      // Ponoć znači "samo dan"; drugo vrijeme (npr. dodir na sat u kalendaru) ostaje.
      final timed = d.hour != 0 || d.minute != 0;
      _default = Schedule(due: d, hasTime: timed, reminders: timed ? const [0] : const []);
    }
    _ctrl.addListener(_reparse);
  }

  void _reparse() {
    final r = _ctrl.text.trim().isEmpty ? null : QuickAddParser.parse(_ctrl.text, DateTime.now(), ignore: _ignore);
    _ctrl.spans = r?.spans ?? const [];
    setState(() => _r = r);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Uklanja prepoznate dijelove date vrste: tekst ostaje u naslovu.
  void _keepInTitle(Set<QuickToken> kinds, {String? text}) {
    for (final s in _r?.spans ?? const <QuickAddSpan>[]) {
      if (kinds.contains(s.kind) && (text == null || s.key == text.toLowerCase())) _ignore.add(s.key);
    }
    _reparse();
    // Tastatura ostaje otvorena za nastavak pisanja.
    _focus.requestFocus();
  }

  Schedule? get _parsedSchedule {
    final r = _r;
    if (r == null || r.due == null) return null;
    return Schedule(
      due: r.due,
      hasTime: r.hasTime,
      recurrence: r.recurrence,
      every: r.repeatEvery < 2 ? 2 : r.repeatEvery,
      repeatDays: r.repeatDays,
      reminders: r.hasTime ? const [0] : const [],
    );
  }

  Schedule? get _effectiveSchedule => _schedule ?? _parsedSchedule ?? _default;

  Future<void> _pickSchedule() async {
    final s = await showScheduleSheet(context, _effectiveSchedule ?? Schedule.none);
    if (s == null || !mounted) return;
    // Ručni izbor zamjenjuje prepoznati datum; taj tekst ostaje u naslovu.
    _keepInTitle({QuickToken.date, QuickToken.time, QuickToken.repeat});
    setState(() => _schedule = s.isEmpty ? Schedule.none : s);
    _focus.requestFocus();
  }

  Future<void> _pickPriority() async {
    final cs = Theme.of(context).colorScheme;
    final current = _priority ?? _r?.priority ?? 1;
    final v = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var p = 3; p >= 0; p--)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
                leading: Icon(AppIcons.priority, color: priorityColor(p, cs)),
                title: Text(priorityLabel(ctx, p)),
                trailing: p == current ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (v == null || !mounted) return;
    _keepInTitle({QuickToken.priority});
    setState(() => _priority = v);
    _focus.requestFocus();
  }

  Future<void> _pickTag() async {
    final data = context.read<AppData>();
    final have = {...?_r?.tags, ..._tags};
    final options = data.allTags.where((t) => !have.contains(t)).toList();
    final ctrl = TextEditingController();
    final tag = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ctx.tr('tags'), style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            if (options.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in options)
                    ActionChip(
                      avatar: const Icon(AppIcons.tag, size: 16),
                      label: Text(t),
                      onPressed: () => Navigator.pop(ctx, t),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: options.isEmpty,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(labelText: ctx.tr('newTag'), prefixIcon: const Icon(AppIcons.tag)),
              onSubmitted: (v) => Navigator.pop(ctx, v.trim().replaceAll('#', '')),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (tag == null || tag.isEmpty || !mounted) return;
    setState(() => _tags.add(tag));
    _focus.requestFocus();
  }

  /// Upisuje zadatak; [keepOpen] ostavlja list otvoren za sljedeći.
  void _submit({bool keepOpen = false}) {
    final r = _r;
    final data = context.read<AppData>();
    // Inbox se možda učitao tek nakon otvaranja lista.
    _projectId ??= data.inbox?.id;
    final project = _projectId == null ? null : data.projectById(_projectId!);
    if (r == null || project == null) return;
    var assignees = [data.uid];
    if (project.isShared && r.mentions.isNotEmpty) {
      final ids = QuickAddParser.mentionedIds(r.mentions.map((m) => '@$m').join(' '), project.memberNames);
      if (ids.isNotEmpty) assignees = ids;
    }
    final parent = widget.parent;
    final base = TaskItem(
      id: '',
      projectId: project.id,
      sectionId: project.sectionById(_sectionId)?.id,
      parentId: parent?.projectId == project.id ? parent?.id : null,
      sprintId: project.id == widget.projectId ? widget.sprintId : null,
      title: r.title,
      createdBy: data.uid,
      assigneeIds: assignees,
      priority: _priority ?? r.priority ?? 1,
      tags: {...r.tags, ..._tags}.toList(),
    );
    final task = (_effectiveSchedule ?? Schedule.none).applyTo(base);
    data.createTask(task);
    final text = context.tr('addedTo', {'title': r.title, 'project': projectName(context, project)});
    if (keepOpen) {
      _ctrl.clear();
      _ignore.clear();
      _priority = null;
      _tags.clear();
      _schedule = null;
      showSnack(context, text);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: snackDuration, persist: false));
  }

  Color _kindColor(QuickToken k, ColorScheme cs) => switch (k) {
    QuickToken.date || QuickToken.time => cs.primary,
    QuickToken.repeat => cs.tertiary,
    QuickToken.priority => priorityColor(_r?.priority ?? 2, cs),
    QuickToken.tag => const Color(0xFF2F6FDB),
    QuickToken.mention => const Color(0xFFD6409F),
  };

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    _projectId ??= data.inbox?.id;
    _ctrl.colorOf = (k) => _kindColor(k, cs);
    final r = _r;
    final parent = widget.parent;
    final project = _projectId == null ? null : data.projectById(_projectId!);
    final schedule = _effectiveSchedule;
    final priority = _priority ?? r?.priority;
    final chips = <Widget>[];

    Widget chip(IconData icon, String text, Color color, VoidCallback onDeleted, {VoidCallback? onTap}) => InputChip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(text),
      labelStyle: tt.labelLarge?.copyWith(color: color),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      backgroundColor: color.withValues(alpha: 0.08),
      deleteIcon: const Icon(Icons.close_rounded, size: 16),
      deleteIconColor: color,
      deleteButtonTooltipMessage: context.tr('keepInTitle'),
      onDeleted: onDeleted,
      onPressed: onTap,
    );

    if (schedule != null && !schedule.isEmpty) {
      chips.add(
        chip(AppIcons.due, schedule.label(context), cs.primary, () {
          // Bez datuma: ni ručni, ni prepoznati, ni zadani.
          setState(() {
            _schedule = null;
            _default = null;
          });
          _keepInTitle({QuickToken.date, QuickToken.time, QuickToken.repeat});
        }, onTap: _pickSchedule),
      );
    }
    if (priority != null) {
      chips.add(
        chip(AppIcons.priority, priorityLabel(context, priority), priorityColor(priority, cs), () {
          setState(() => _priority = null);
          _keepInTitle({QuickToken.priority});
        }, onTap: _pickPriority),
      );
    }
    for (final t in {...?r?.tags, ..._tags}) {
      chips.add(
        chip(AppIcons.tag, t, const Color(0xFF2F6FDB), () {
          if (_tags.remove(t)) setState(() {});
          _keepInTitle({QuickToken.tag}, text: '#$t');
        }),
      );
    }
    for (final m in r?.mentions ?? const <String>[]) {
      chips.add(
        chip(
          Icons.alternate_email_rounded,
          m,
          const Color(0xFFD6409F),
          () => _keepInTitle({QuickToken.mention}, text: '@$m'),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 16),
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
            focusNode: _focus,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            minLines: 1,
            maxLines: 3,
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
          // Tačno ono što postaje naslov, da nema nedoumice.
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            child: r == null || r.spans.isEmpty
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 10, left: 4),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${context.tr('titleWillBe')} ',
                            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                          TextSpan(
                            text: r.title,
                            style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          if (chips.isNotEmpty) ...[Wrap(spacing: 8, runSpacing: 8, children: chips), const SizedBox(height: 10)],
          // Ručno dodavanje postavki, bez pisanja.
          Row(
            children: [
              _ToolButton(
                icon: AppIcons.due,
                label: context.tr('schedule'),
                active: schedule != null && !schedule.isEmpty,
                onTap: _pickSchedule,
              ),
              const SizedBox(width: 8),
              _ToolButton(
                icon: AppIcons.priority,
                label: context.tr('priority'),
                active: priority != null,
                onTap: _pickPriority,
              ),
              const SizedBox(width: 8),
              _ToolButton(
                icon: AppIcons.tag,
                label: context.tr('tag'),
                active: _tags.isNotEmpty || (r?.tags.isNotEmpty ?? false),
                onTap: _pickTag,
              ),
            ],
          ),
          if (chips.isEmpty && r == null)
            Padding(
              padding: const EdgeInsets.only(top: 10, left: 4),
              child: Text(context.tr('quickAddTip'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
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
                        showCheckmark: false,
                        avatar: p.emoji.isEmpty
                            ? Icon(p.isInbox ? AppIcons.inbox : AppIcons.project, size: 18, color: Color(p.colorValue))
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
                          showCheckmark: false,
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

/// Dugme za ručno dodavanje postavke; obojeno kad je postavka izabrana.
class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.icon, required this.label, required this.onTap, this.active = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        color: active ? cs.primaryContainer : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: active ? cs.primary : cs.onSurfaceVariant),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(
                      context,
                    ).textTheme.labelLarge?.copyWith(color: active ? cs.onPrimaryContainer : cs.onSurface),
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

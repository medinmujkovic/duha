import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../logic/task_tree.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import 'app_icons.dart';
import 'helpers.dart';
import 'quick_add.dart';
import 'task_tile.dart';

/// Kako se zadaci projekta grupišu u listi.
enum TaskGrouping { section, due, priority, tag, assignee }

/// Najdublji nivo uvlačenja; dublji podzadaci se prikazuju na ovom nivou.
const maxIndent = 3;

class _Group {
  _Group(this.key, this.title, {this.section, this.color, this.icon});

  final String key;
  final String title;
  final Section? section;
  final Color? color;
  final IconData? icon;
  final List<TaskItem> roots = [];
}

/// Zadaci projekta po sekcijama (ili po roku, prioritetu, oznaci, osobi),
/// s podzadacima uvučenim ispod glavnog zadatka.
class ProjectTaskList extends StatefulWidget {
  const ProjectTaskList({
    super.key,
    required this.project,
    required this.open,
    this.done = const [],
    this.grouping = TaskGrouping.section,
    this.header,
  });

  final Project project;
  final List<TaskItem> open;
  final List<TaskItem> done;
  final TaskGrouping grouping;
  final Widget? header;

  @override
  State<ProjectTaskList> createState() => _ProjectTaskListState();
}

class _ProjectTaskListState extends State<ProjectTaskList> {
  final Set<String> _collapsed = {};

  List<_Group> _groups(BuildContext context, TaskTree tree) {
    final p = widget.project;
    final cs = Theme.of(context).colorScheme;
    final roots = widget.open.where(tree.isRoot).toList()..sort(TaskLogic.compare);
    final groups = <_Group>[];
    _Group group(String key, String title, {Section? section, Color? color, IconData? icon}) {
      for (final g in groups) {
        if (g.key == key) return g;
      }
      final g = _Group(key, title, section: section, color: color, icon: icon);
      groups.add(g);
      return g;
    }

    switch (widget.grouping) {
      case TaskGrouping.section:
        final none = group('', context.tr('noSection'));
        for (final s in p.sections) {
          group(s.id, s.name, section: s);
        }
        for (final t in roots) {
          final s = p.sectionById(t.sectionId);
          (s == null ? none : group(s.id, s.name, section: s)).roots.add(t);
        }
      case TaskGrouping.due:
        final now = DateTime.now();
        final today = TaskLogic.dayOf(now);
        final order = [
          ('overdue', context.tr('overdue'), cs.error),
          ('today', context.tr('today'), cs.primary),
          ('tomorrow', context.tr('tomorrow'), null),
          ('week', context.tr('next7Days'), null),
          ('later', context.tr('later'), null),
          ('none', context.tr('noDate'), null),
        ];
        for (final o in order) {
          group(o.$1, o.$2, color: o.$3);
        }
        for (final t in roots) {
          final due = t.dueDate;
          final key = due == null
              ? 'none'
              : TaskLogic.isOverdue(t, now)
              ? 'overdue'
              : switch (TaskLogic.dayOf(due).difference(today).inDays) {
                  0 => 'today',
                  1 => 'tomorrow',
                  < 8 => 'week',
                  _ => 'later',
                };
          groups.firstWhere((g) => g.key == key).roots.add(t);
        }
      case TaskGrouping.priority:
        for (var pr = 3; pr >= 0; pr--) {
          group('$pr', priorityLabel(context, pr), color: priorityColor(pr, cs), icon: AppIcons.priority);
        }
        for (final t in roots) {
          groups.firstWhere((g) => g.key == '${t.priority}').roots.add(t);
        }
      case TaskGrouping.tag:
        for (final t in roots) {
          final tag = t.tags.isEmpty ? null : t.tags.first;
          group(tag ?? '', tag ?? context.tr('noTag'), icon: tag == null ? null : AppIcons.tag).roots.add(t);
        }
        groups.sort((a, b) => a.key.isEmpty ? 1 : (b.key.isEmpty ? -1 : a.key.compareTo(b.key)));
      case TaskGrouping.assignee:
        for (final t in roots) {
          if (t.assigneeIds.isEmpty) {
            group('', context.tr('unassigned')).roots.add(t);
          }
          for (final id in t.assigneeIds) {
            group(id, p.nameOf(id), icon: AppIcons.assignee).roots.add(t);
          }
        }
    }
    return groups;
  }

  List<Widget> _taskRows(TaskTree tree, TaskItem t, int depth) {
    final children = tree.childrenOf(t);
    final key = '${t.projectId}/${t.id}';
    final collapsed = _collapsed.contains(key);
    return [
      TaskTile(
        key: ValueKey('tile-$key'),
        task: t,
        project: widget.project,
        depth: depth,
        childCount: children.length,
        collapsed: collapsed,
        onToggleCollapse: () => setState(() => collapsed ? _collapsed.remove(key) : _collapsed.add(key)),
      ),
      if (!collapsed)
        for (final c in children) ..._taskRows(tree, c, depth < maxIndent ? depth + 1 : maxIndent),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tree = TaskTree(widget.open);
    final groups = _groups(context, tree);
    final bySection = widget.grouping == TaskGrouping.section;
    final hasHeaders = !bySection || widget.project.sections.isNotEmpty;

    final rows = <Widget>[
      ?widget.header,
      if (widget.open.isEmpty && widget.done.isEmpty && !(bySection && widget.project.sections.isNotEmpty))
        EmptyState(icon: Icons.inbox_outlined, text: context.tr('emptyList')),
    ];
    for (final g in groups) {
      final isSection = g.section != null;
      if (g.roots.isEmpty && !isSection) continue;
      if (hasHeaders) {
        rows.add(
          isSection
              ? _SectionHeaderRow(
                  project: widget.project,
                  section: g.section!,
                  count: g.roots.length,
                  tasks: widget.open,
                )
              : SectionHeader(g.title, color: g.color, count: g.roots.length),
        );
      }
      if (isSection && g.roots.isEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 6),
            child: Text(context.tr('sectionEmpty'), style: Theme.of(context).textTheme.bodySmall),
          ),
        );
      }
      for (final t in g.roots) {
        rows.addAll(_taskRows(tree, t, 0));
      }
    }
    if (bySection) rows.add(_AddSectionButton(project: widget.project));
    if (widget.done.isNotEmpty) {
      rows.add(SectionHeader(context.tr('statusDone'), color: cs.onSurfaceVariant, count: widget.done.length));
      for (final t in widget.done) {
        rows.add(TaskTile(key: ValueKey('done-${t.id}'), task: t, project: widget.project, showSection: true));
      }
    }
    rows.add(const SizedBox(height: 120));
    return ListView(children: rows);
  }
}

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({required this.project, required this.section, required this.count, required this.tasks});

  final Project project;
  final Section section;
  final int count;
  final List<TaskItem> tasks;

  Future<void> _menu(BuildContext context, String action) async {
    final repo = context.read<AppData>().repo;
    switch (action) {
      case 'rename':
        final name = await promptText(
          context,
          title: context.tr('renameSection'),
          label: context.tr('sectionName'),
          initial: section.name,
        );
        if (name != null && name.isNotEmpty && context.mounted) {
          fire(context, () => repo.renameSection(project, section.id, name));
        }
      case 'up':
        fire(context, () => repo.moveSection(project, section.id, -1));
      case 'down':
        fire(context, () => repo.moveSection(project, section.id, 1));
      case 'delete':
        final ok = await confirm(
          context,
          context.tr('deleteSectionConfirm', {'name': section.name}),
          okLabel: context.tr('delete'),
          danger: true,
        );
        if (ok && context.mounted) fire(context, () => repo.deleteSection(project, section.id, tasks));
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = project.sections.indexWhere((s) => s.id == section.id);
    return SectionHeader(
      section.name,
      count: count,
      padding: const EdgeInsets.fromLTRB(pagePadding, 22, 4, 4),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.tr('addTaskToSection'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_rounded),
            onPressed: () => showQuickAdd(context, projectId: project.id, sectionId: section.id),
          ),
          PopupMenuButton<String>(
            tooltip: context.tr('more'),
            onSelected: (v) => _menu(context, v),
            itemBuilder: (ctx) => [
              PopupMenuItem(value: 'rename', child: Text(ctx.tr('renameSection'))),
              if (index > 0) PopupMenuItem(value: 'up', child: Text(ctx.tr('moveUp'))),
              if (index < project.sections.length - 1) PopupMenuItem(value: 'down', child: Text(ctx.tr('moveDown'))),
              PopupMenuItem(value: 'delete', child: Text(ctx.tr('deleteSection'))),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddSectionButton extends StatelessWidget {
  const _AddSectionButton({required this.project});

  final Project project;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, pagePadding, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(AppIcons.section),
          label: Text(context.tr('addSection')),
          onPressed: () async {
            final name = await promptText(
              context,
              title: context.tr('addSection'),
              label: context.tr('sectionName'),
              okLabel: context.tr('create'),
            );
            if (name == null || name.isEmpty || !context.mounted) return;
            fire(context, () => context.read<AppData>().repo.addSection(project, name));
          },
        ),
      ),
    );
  }
}

/// Izbor grupisanja (ikona u traci projekta).
class GroupingButton extends StatelessWidget {
  const GroupingButton({super.key, required this.value, required this.onChanged, this.showAssignee = true});

  final TaskGrouping value;
  final ValueChanged<TaskGrouping> onChanged;
  final bool showAssignee;

  static String label(BuildContext context, TaskGrouping g) => context.tr(switch (g) {
    TaskGrouping.section => 'groupSection',
    TaskGrouping.due => 'groupDue',
    TaskGrouping.priority => 'groupPriority',
    TaskGrouping.tag => 'groupTag',
    TaskGrouping.assignee => 'groupAssignee',
  });

  static IconData icon(TaskGrouping g) => switch (g) {
    TaskGrouping.section => AppIcons.section,
    TaskGrouping.due => AppIcons.due,
    TaskGrouping.priority => AppIcons.priority,
    TaskGrouping.tag => AppIcons.tag,
    TaskGrouping.assignee => AppIcons.assignee,
  };

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<TaskGrouping>(
      tooltip: context.tr('groupBy'),
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (ctx) => [
        for (final g in TaskGrouping.values)
          if (g != TaskGrouping.assignee || showAssignee)
            PopupMenuItem(
              value: g,
              child: Row(children: [Icon(icon(g), size: 20), const SizedBox(width: 12), Text(label(ctx, g))]),
            ),
      ],
      child: Chip(avatar: Icon(icon(value), size: 18), label: Text(label(context, value))),
    );
  }
}

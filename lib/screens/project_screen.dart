import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/activity.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/app_icons.dart';
import '../ui/chat_view.dart';
import '../ui/helpers.dart';
import '../ui/kanban_board.dart';
import '../ui/project_task_list.dart';
import '../ui/quick_add.dart';
import 'project_fields_screen.dart';
import 'projects_screen.dart';
import 'sprint_screen.dart';
import 'templates_screen.dart';

/// Jedan projekat (ili Inbox): zadaci po sekcijama, ploča, sprintovi, a kod
/// podijeljenog projekta i chat, aktivnost i članovi.
class ProjectScreen extends StatefulWidget {
  const ProjectScreen({super.key, required this.projectId, this.initialTab});

  final String projectId;

  /// 'tasks', 'sprints', 'chat', 'activity' ili 'members'.
  final String? initialTab;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> {
  bool _board = false;
  bool _showDone = false;
  TaskGrouping _grouping = TaskGrouping.section;
  // Završeni zadaci se čitaju tek kad server potvrdi projekat (novi projekat
  // napravljen upravo sada), inače bi pravila odbila čitanje.
  Stream<List<TaskItem>>? _doneStream;
  bool _waited = false;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _wait = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _waited = true);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  Future<void> _invite(Project p) async {
    final data = context.read<AppData>();
    var code = p.inviteCode;
    if (code == null) {
      try {
        code = await data.repo.regenerateInviteCode(p, data.uid);
      } catch (e) {
        if (mounted) showSnack(context, friendlyError(context.lang, e));
        return;
      }
    }
    if (!mounted) return;
    final shown = code;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('inviteCode')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              shown,
              style: Theme.of(ctx).textTheme.displaySmall?.copyWith(letterSpacing: 8, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(ctx.tr('inviteText', {'name': p.name, 'code': shown}), textAlign: TextAlign.center),
          ],
        ),
        actions: [
          if (p.canManage(data.uid))
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                fire(context, () => data.repo.regenerateInviteCode(p, data.uid));
              },
              child: Text(ctx.tr('newCode')),
            ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: ctx.tr('inviteText', {'name': p.name, 'code': shown})));
              Navigator.pop(ctx);
              showSnack(context, context.tr('copied'));
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(ctx.tr('copy')),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              shareInvite(context, p, shown);
            },
            icon: const Icon(Icons.share_rounded, size: 18),
            label: Text(ctx.tr('share')),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(Project p) async {
    final r = await showProjectEditor(context, project: p);
    if (r == null || !mounted) return;
    fire(context, () => context.read<AppData>().repo.updateProject(p.id, name: r.name, emoji: r.emoji, color: r.color));
  }

  Future<void> _leave(Project p) async {
    final data = context.read<AppData>();
    if (p.ownerId == data.uid) {
      showSnack(context, context.tr('ownerCannotLeave'));
      return;
    }
    final ok = await confirm(
      context,
      context.tr('leaveConfirm', {'name': p.name}),
      okLabel: context.tr('leaveProject'),
      danger: true,
    );
    if (!ok || !mounted) return;
    Navigator.of(context).pop();
    await data.repo.leaveProject(p, data.uid, data.displayName);
  }

  Future<void> _delete(Project p) async {
    final ok = await confirm(
      context,
      context.tr('deleteProjectConfirm', {'name': p.name}),
      okLabel: context.tr('delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final repo = context.read<AppData>().repo;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    Navigator.of(context).pop();
    try {
      await repo.deleteProject(p);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(lang, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final p = data.projectById(widget.projectId);
    if (p == null && !_waited) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (p != null && p.synced) _doneStream ??= data.repo.streamRecentDone(widget.projectId);
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(icon: Icons.lock_outline_rounded, text: context.tr('notFound')),
      );
    }
    final manager = p.canManage(data.uid);
    final tabs = <(String, String, IconData)>[
      ('tasks', context.tr('tasks'), Icons.checklist_rounded),
      ('sprints', context.tr('sprints'), AppIcons.sprint),
      if (p.isShared) ('chat', context.tr('chat'), AppIcons.chat),
      if (p.isShared) ('activity', context.tr('activity'), AppIcons.activity),
      if (p.isShared) ('members', context.tr('members'), AppIcons.members),
    ];
    final initial = tabs.indexWhere((t) => t.$1 == widget.initialTab);
    final color = Color(p.colorValue);
    final cs = Theme.of(context).colorScheme;

    return DefaultTabController(
      key: ValueKey('tabs-${tabs.length}'),
      length: tabs.length,
      initialIndex: initial < 0 ? 0 : initial,
      child: Scaffold(
        appBar: AppBar(
          // Boja projekta u zaglavlju: uvijek se vidi u kojem ste projektu.
          backgroundColor: Color.alphaBlend(color.withValues(alpha: 0.14), cs.surface),
          titleSpacing: 4,
          title: Row(
            children: [
              ProjectBadge(project: p, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(projectName(context, p), maxLines: 2, overflow: TextOverflow.visible),
                    Text(
                      p.isInbox
                          ? context.tr('inboxHint')
                          : p.isShared
                          ? context.tr('membersCount', {'n': '${p.memberIds.length}'})
                          : context.tr('personalProject'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (!p.isInbox && manager)
              IconButton(tooltip: context.tr('invite'), icon: const Icon(AppIcons.invite), onPressed: () => _invite(p)),
            PopupMenuButton<String>(
              tooltip: context.tr('more'),
              onSelected: (v) => switch (v) {
                'edit' => _edit(p),
                'fields' => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => ProjectFieldsScreen(projectId: p.id))),
                'template' => saveProjectAsTemplate(context, p),
                'leave' => _leave(p),
                _ => _delete(p),
              },
              itemBuilder: (ctx) => [
                if (manager && !p.isInbox) PopupMenuItem(value: 'edit', child: Text(ctx.tr('editProject'))),
                if (manager) PopupMenuItem(value: 'fields', child: Text(ctx.tr('customFields'))),
                if (!p.isInbox) PopupMenuItem(value: 'template', child: Text(ctx.tr('saveAsTemplate'))),
                if (p.isShared && p.ownerId != data.uid)
                  PopupMenuItem(value: 'leave', child: Text(ctx.tr('leaveProject'))),
                if (!p.isInbox && p.ownerId == data.uid)
                  PopupMenuItem(value: 'delete', child: Text(ctx.tr('deleteProject'))),
              ],
            ),
          ],
          bottom: tabs.length < 2
              ? null
              : TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorColor: color,
                  tabs: [
                    for (final t in tabs) Tab(icon: Icon(t.$3, size: 20), text: t.$2, iconMargin: EdgeInsets.zero),
                  ],
                ),
        ),
        floatingActionButton: Builder(
          builder: (context) {
            final tc = DefaultTabController.of(context);
            return AnimatedBuilder(
              animation: tc,
              builder: (context, _) => AnimatedScale(
                duration: const Duration(milliseconds: 200),
                scale: tabs[tc.index].$1 == 'tasks' ? 1 : 0,
                child: AddFab(
                  heroTag: 'fab-project',
                  tooltip: context.tr('newTask'),
                  onPressed: tabs[tc.index].$1 == 'tasks' ? () => showQuickAdd(context, projectId: p.id) : null,
                ),
              ),
            );
          },
        ),
        body: TabBarView(
          children: [
            for (final t in tabs)
              switch (t.$1) {
                'tasks' => _tasksTab(context, p),
                'sprints' => SprintsTab(project: p),
                'chat' => ChatView(project: p),
                'activity' => ActivityList(projectId: p.id),
                _ => MembersList(project: p),
              },
          ],
        ),
      ),
    );
  }

  Widget _tasksTab(BuildContext context, Project p) {
    final data = context.watch<AppData>();
    final open = data.openIn(p.id);
    return StreamBuilder<List<TaskItem>>(
      stream: _doneStream,
      builder: (context, snap) {
        final done = [...(snap.data ?? const <TaskItem>[])]
          ..sort((a, b) => (b.completedAt ?? DateTime(0)).compareTo(a.completedAt ?? DateTime(0)));
        final toolbar = SizedBox(
          height: 58,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: pagePadding, vertical: 9),
            children: [
              IconSwitch(
                value: _board,
                onChanged: (v) => setState(() => _board = v),
                off: (Icons.view_agenda_outlined, context.tr('listView')),
                on: (Icons.view_kanban_outlined, context.tr('boardView')),
              ),
              if (!_board) ...[
                const SizedBox(width: 8),
                GroupingButton(
                  value: _grouping,
                  showAssignee: p.isShared,
                  onChanged: (g) => setState(() => _grouping = g),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(context.tr('showDone')),
                  selected: _showDone,
                  onSelected: (v) => setState(() => _showDone = v),
                ),
              ],
            ],
          ),
        );
        return Column(
          children: [
            toolbar,
            Expanded(
              child: _board
                  ? KanbanBoard(project: p, open: open)
                  : ProjectTaskList(project: p, open: open, done: _showDone ? done : const [], grouping: _grouping),
            ),
          ],
        );
      },
    );
  }
}

class ActivityList extends StatefulWidget {
  const ActivityList({super.key, required this.projectId});

  final String projectId;

  @override
  State<ActivityList> createState() => _ActivityListState();
}

class _ActivityListState extends State<ActivityList> {
  late final Stream<List<Activity>> _stream = context.read<AppData>().repo.streamActivity(widget.projectId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Activity>>(
      stream: _stream,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final items = snap.data!;
        if (items.isEmpty) return EmptyState(icon: AppIcons.activity, text: context.tr('activityEmpty'));
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 120),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final a = items[i];
            final at = a.createdAt;
            return ListTile(
              leading: MemberAvatar(name: a.actorName, radius: 18),
              title: Text(activityText(context, a)),
              subtitle: at == null ? null : Text(formatDue(context, at, true)),
            );
          },
        );
      },
    );
  }
}

class MembersList extends StatelessWidget {
  const MembersList({super.key, required this.project});

  final Project project;

  @override
  Widget build(BuildContext context) {
    final data = context.read<AppData>();
    final repo = data.repo;
    final p = project;
    final iAmOwner = p.ownerId == data.uid;
    final iManage = p.canManage(data.uid);
    final ids = [...p.memberIds]
      ..sort((a, b) {
        final ra = p.roleOf(a).index, rb = p.roleOf(b).index;
        if (ra != rb) return ra.compareTo(rb);
        return p.nameOf(a).toLowerCase().compareTo(p.nameOf(b).toLowerCase());
      });
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 120),
      children: [
        for (final id in ids)
          ListTile(
            leading: MemberAvatar(name: p.nameOf(id), radius: 20),
            title: Text(p.nameOf(id) + (id == data.uid ? ' (${context.tr('assignMe')})' : '')),
            subtitle: Text(roleLabel(context, p.roleOf(id))),
            trailing: (iManage && id != data.uid && p.roleOf(id) != MemberRole.owner)
                ? PopupMenuButton<String>(
                    onSelected: (v) async {
                      switch (v) {
                        case 'admin':
                          fire(context, () => repo.setRole(p.id, id, MemberRole.admin));
                        case 'member':
                          fire(context, () => repo.setRole(p.id, id, MemberRole.member));
                        case 'owner':
                          final ok = await confirm(context, context.tr('makeOwner'));
                          if (ok && context.mounted) fire(context, () => repo.transferOwnership(p, id));
                        case 'remove':
                          fire(context, () => repo.removeMember(p.id, id));
                      }
                    },
                    itemBuilder: (ctx) => [
                      if (p.roleOf(id) == MemberRole.member)
                        PopupMenuItem(value: 'admin', child: Text(ctx.tr('makeAdmin'))),
                      if (p.roleOf(id) == MemberRole.admin)
                        PopupMenuItem(value: 'member', child: Text(ctx.tr('makeMember'))),
                      if (iAmOwner) PopupMenuItem(value: 'owner', child: Text(ctx.tr('makeOwner'))),
                      PopupMenuItem(value: 'remove', child: Text(ctx.tr('removeMember'))),
                    ],
                  )
                : null,
          ),
      ],
    );
  }
}

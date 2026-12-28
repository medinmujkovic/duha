import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/space.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/chat_view.dart';
import '../ui/helpers.dart';
import '../ui/kanban_board.dart';
import '../ui/quick_add.dart';
import '../ui/task_tile.dart';
import 'sprint_screen.dart';

class SpaceScreen extends StatefulWidget {
  const SpaceScreen({super.key, required this.spaceId, this.initialTab});

  final String spaceId;

  /// 'tasks', 'sprints', 'chat', 'activity' ili 'members'.
  final String? initialTab;

  @override
  State<SpaceScreen> createState() => _SpaceScreenState();
}

class _SpaceScreenState extends State<SpaceScreen> {
  String? _projectId;
  bool _board = false;
  bool _showDone = false;
  late final Stream<List<TaskItem>> _doneStream =
      context.read<AppData>().repo.streamRecentDone(widget.spaceId);

  Future<void> _invite(Space s) async {
    final data = context.read<AppData>();
    final code = s.inviteCode ?? '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('inviteCode')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SelectableText(code,
              style: Theme.of(ctx).textTheme.displaySmall?.copyWith(letterSpacing: 8, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Text(ctx.tr('inviteText', {'name': s.name, 'code': code}), textAlign: TextAlign.center),
        ]),
        actions: [
          if (s.canManage(data.uid))
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                fire(context, () => data.repo.regenerateInviteCode(s, data.uid));
              },
              child: Text(ctx.tr('newCode')),
            ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: ctx.tr('inviteText', {'name': s.name, 'code': code})));
              Navigator.pop(ctx);
              showSnack(context, context.tr('copied'));
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(ctx.tr('copy')),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              shareInvite(context, s);
            },
            icon: const Icon(Icons.share_rounded, size: 18),
            label: Text(ctx.tr('share')),
          ),
        ],
      ),
    );
  }

  Future<void> _rename(Space s) async {
    final name = await promptText(context, title: context.tr('renameGroup'), label: context.tr('groupName'), initial: s.name);
    if (name == null || name.isEmpty || !mounted) return;
    fire(context, () => context.read<AppData>().repo.updateSpace(s.id, name: name));
  }

  Future<void> _leave(Space s) async {
    final data = context.read<AppData>();
    if (s.ownerId == data.uid) {
      showSnack(context, context.tr('ownerCannotLeave'));
      return;
    }
    final ok = await confirm(context, context.tr('leaveConfirm', {'name': s.name}), okLabel: context.tr('leaveGroup'), danger: true);
    if (!ok || !mounted) return;
    Navigator.of(context).pop();
    await data.repo.leaveSpace(s, data.uid, data.displayName);
  }

  Future<void> _delete(Space s) async {
    final ok = await confirm(context, context.tr('deleteGroupConfirm', {'name': s.name}),
        okLabel: context.tr('delete'), danger: true);
    if (!ok || !mounted) return;
    final repo = context.read<AppData>().repo;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    Navigator.of(context).pop();
    try {
      await repo.deleteSpace(s);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(lang, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final space = data.spaceById(widget.spaceId);
    if (space == null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.lock_outline_rounded, text: context.tr('notFound')));
    }
    final isGroup = !space.isPersonal;
    final manager = space.isPersonal || space.canManage(data.uid);
    final tabs = <(String, String)>[
      ('tasks', context.tr('tasks')),
      ('sprints', context.tr('sprints')),
      if (isGroup) ('chat', context.tr('chat')),
      if (isGroup) ('activity', context.tr('activity')),
      if (isGroup) ('members', context.tr('members')),
    ];
    final initial = tabs.indexWhere((t) => t.$1 == widget.initialTab);

    return DefaultTabController(
      length: tabs.length,
      initialIndex: initial < 0 ? 0 : initial,
      child: Scaffold(
        appBar: AppBar(
          title: Text(space.name),
          actions: [
            if (isGroup)
              IconButton(
                tooltip: context.tr('invite'),
                icon: const Icon(Icons.person_add_alt_1_outlined),
                onPressed: () => _invite(space),
              ),
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'rename' => _rename(space),
                'leave' => _leave(space),
                _ => _delete(space),
              },
              itemBuilder: (ctx) => [
                if (manager) PopupMenuItem(value: 'rename', child: Text(ctx.tr('rename'))),
                if (isGroup && space.ownerId != data.uid)
                  PopupMenuItem(value: 'leave', child: Text(ctx.tr('leaveGroup'))),
                if (isGroup && space.ownerId == data.uid)
                  PopupMenuItem(value: 'delete', child: Text(ctx.tr('deleteGroup'))),
              ],
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final t in tabs) Tab(text: t.$2)],
          ),
        ),
        floatingActionButton: Builder(builder: (context) {
          final tc = DefaultTabController.of(context);
          return AnimatedBuilder(
            animation: tc,
            builder: (context, _) => AnimatedScale(
              duration: const Duration(milliseconds: 200),
              scale: tabs[tc.index].$1 == 'tasks' ? 1 : 0,
              child: FloatingActionButton(
                heroTag: 'fab-space',
                tooltip: context.tr('newTask'),
                onPressed: tabs[tc.index].$1 == 'tasks'
                    ? () => showQuickAdd(context, spaceId: space.id, projectId: _projectId)
                    : null,
                child: const Icon(Icons.add_rounded),
              ),
            ),
          );
        }),
        body: TabBarView(children: [
          for (final t in tabs)
            switch (t.$1) {
              'tasks' => _tasksTab(context, space),
              'sprints' => SprintsTab(space: space),
              'chat' => ChatView(space: space),
              'activity' => ActivityList(spaceId: space.id),
              _ => MembersList(space: space),
            },
        ]),
      ),
    );
  }

  Widget _tasksTab(BuildContext context, Space space) {
    final data = context.watch<AppData>();
    final projects = data.projectsIn(space.id);
    bool inFilter(TaskItem t) => _projectId == null || t.projectId == _projectId;
    final open = data.openIn(space.id).where(inFilter).toList();
    return StreamBuilder<List<TaskItem>>(
      stream: _doneStream,
      builder: (context, snap) {
        final done = (snap.data ?? const <TaskItem>[]).where(inFilter).toList()
          ..sort((a, b) => (b.completedAt ?? DateTime(0)).compareTo(a.completedAt ?? DateTime(0)));
        final toolbar = SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.view_agenda_outlined, size: 18)),
                  ButtonSegment(value: true, icon: Icon(Icons.view_kanban_outlined, size: 18)),
                ],
                selected: {_board},
                onSelectionChanged: (v) => setState(() => _board = v.first),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(context.tr('showDone')),
                selected: _showDone,
                onSelected: (v) => setState(() => _showDone = v),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(context.tr('allProjects')),
                selected: _projectId == null,
                onSelected: (_) => setState(() => _projectId = null),
              ),
              for (final p in projects) ...[
                const SizedBox(width: 6),
                ChoiceChip(
                  avatar: CircleAvatar(backgroundColor: Color(p.colorValue), radius: 5),
                  label: Text(p.name),
                  selected: _projectId == p.id,
                  onSelected: (_) => setState(() => _projectId = _projectId == p.id ? null : p.id),
                ),
              ],
            ],
          ),
        );
        return Column(children: [
          toolbar,
          Expanded(
            child: _board
                ? KanbanBoard(space: space, open: open, done: done)
                : TaskSections(space: space, open: open, done: _showDone ? done : const []),
          ),
        ]);
      },
    );
  }
}

class ActivityList extends StatefulWidget {
  const ActivityList({super.key, required this.spaceId});

  final String spaceId;

  @override
  State<ActivityList> createState() => _ActivityListState();
}

class _ActivityListState extends State<ActivityList> {
  late final Stream<List<Activity>> _stream = context.read<AppData>().repo.streamActivity(widget.spaceId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Activity>>(
      stream: _stream,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final items = snap.data!;
        if (items.isEmpty) return EmptyState(icon: Icons.history_rounded, text: context.tr('activityEmpty'));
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
  const MembersList({super.key, required this.space});

  final Space space;

  @override
  Widget build(BuildContext context) {
    final data = context.read<AppData>();
    final repo = data.repo;
    final iAmOwner = space.ownerId == data.uid;
    final iManage = space.canManage(data.uid);
    final ids = [...space.memberIds]..sort((a, b) {
        final ra = space.roleOf(a).index, rb = space.roleOf(b).index;
        if (ra != rb) return ra.compareTo(rb);
        return space.nameOf(a).toLowerCase().compareTo(space.nameOf(b).toLowerCase());
      });
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 120),
      children: [
        for (final id in ids)
          ListTile(
            leading: MemberAvatar(name: space.nameOf(id), radius: 20),
            title: Text(space.nameOf(id) + (id == data.uid ? ' (${context.tr('assignMe')})' : '')),
            subtitle: Text(roleLabel(context, space.roleOf(id))),
            trailing: (iManage && id != data.uid && space.roleOf(id) != MemberRole.owner)
                ? PopupMenuButton<String>(
                    onSelected: (v) async {
                      switch (v) {
                        case 'admin':
                          fire(context, () => repo.setRole(space.id, id, MemberRole.admin));
                        case 'member':
                          fire(context, () => repo.setRole(space.id, id, MemberRole.member));
                        case 'owner':
                          final ok = await confirm(context, context.tr('makeOwner'));
                          if (ok && context.mounted) fire(context, () => repo.transferOwnership(space, id));
                        case 'remove':
                          fire(context, () => repo.removeMember(space.id, id));
                      }
                    },
                    itemBuilder: (ctx) => [
                      if (space.roleOf(id) == MemberRole.member)
                        PopupMenuItem(value: 'admin', child: Text(ctx.tr('makeAdmin'))),
                      if (space.roleOf(id) == MemberRole.admin)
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

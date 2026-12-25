import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/space.dart';
import '../services/app_data.dart';
import '../services/repository.dart';
import '../services/settings_controller.dart';
import '../ui/helpers.dart';
import 'home_shell.dart';
import 'project_screen.dart';
import 'space_screen.dart';

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  static Future<void> createGroup(BuildContext context) async {
    final name = await promptText(context,
        title: context.tr('newGroup'), label: context.tr('groupName'), okLabel: context.tr('create'));
    if (name == null || name.isEmpty || !context.mounted) return;
    final data = context.read<AppData>();
    try {
      final id = await data.repo.createGroup(name, data.uid, data.displayName,
          color: appPalette[DateTime.now().second % appPalette.length].toARGB32());
      if (!context.mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => SpaceScreen(spaceId: id)));
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  static Future<void> join(BuildContext context) async {
    final code = await promptText(context,
        title: context.tr('joinGroup'),
        label: context.tr('enterCode'),
        okLabel: context.tr('join'),
        capitalization: TextCapitalization.characters);
    if (code == null || code.isEmpty || !context.mounted) return;
    final data = context.read<AppData>();
    try {
      final name = await data.repo.joinByCode(code, data.uid, data.displayName);
      if (context.mounted) showSnack(context, context.tr('joined', {'name': name}));
    } on JoinException catch (e) {
      if (context.mounted) {
        showSnack(context, context.tr(e.code == 'alreadyMember' ? 'alreadyMember' : 'codeNotFound'));
      }
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  static Future<void> createProject(BuildContext context, Space space) async {
    final result = await showProjectEditor(context);
    if (result == null || !context.mounted) return;
    final data = context.read<AppData>();
    try {
      final id = await data.repo.addProject(space.id, result.name, data.uid,
          description: result.description, color: result.color);
      if (!context.mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectScreen(spaceId: space.id, projectId: id)));
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final settings = context.watch<SettingsController>();
    final personal = data.personal;
    var i = 0;

    Widget projectsOf(Space s) {
      final projects = data.projectsIn(s.id);
      return Column(children: [
        for (final p in projects) _ProjectCard(space: s, project: p, index: i++),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => createProject(context, s),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.tr('newProject')),
            ),
          ),
        ),
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('projects')),
        actions: [
          IconButton(
            tooltip: context.tr('joinGroup'),
            icon: const Icon(Icons.login_rounded),
            onPressed: () => join(context),
          ),
          IconButton(
            tooltip: context.tr('newGroup'),
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () => createGroup(context),
          ),
          if (MediaQuery.sizeOf(context).width < 640) const ProfileButton(),
        ],
      ),
      body: !data.loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                if (personal != null) ...[
                  _SpaceHeader(space: personal, openCount: data.openIn(personal.id).length),
                  projectsOf(personal),
                ],
                SectionHeader(context.tr('groups'), count: data.groups.length),
                if (data.groups.isEmpty)
                  EmptyState(
                    icon: Icons.groups_2_outlined,
                    text: context.tr('noGroups'),
                    action: Wrap(spacing: 8, children: [
                      FilledButton.icon(
                        onPressed: () => createGroup(context),
                        icon: const Icon(Icons.group_add_outlined),
                        label: Text(context.tr('newGroup')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => join(context),
                        icon: const Icon(Icons.login_rounded),
                        label: Text(context.tr('join')),
                      ),
                    ]),
                  ),
                for (final g in data.groups) ...[
                  _SpaceHeader(
                    space: g,
                    openCount: data.openIn(g.id).length,
                    unread: (data.lastMessageAt(g.id)?.isAfter(settings.chatSeen(g.id)) ?? false),
                  ),
                  projectsOf(g),
                ],
              ],
            ),
    );
  }
}

class _SpaceHeader extends StatelessWidget {
  const _SpaceHeader({required this.space, required this.openCount, this.unread = false});

  final Space space;
  final int openCount;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = Color(space.colorValue);
    return AppCard(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      color: color.withValues(alpha: 0.08),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SpaceScreen(spaceId: space.id))),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
          child: Icon(space.isPersonal ? Icons.person_rounded : Icons.groups_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(space.name, style: tt.titleMedium),
            Text(
              space.isPersonal
                  ? context.tr('personal')
                  : context.tr('membersCount', {'n': '${space.memberIds.length}'}),
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ]),
        ),
        if (!space.isPersonal)
          SizedBox(
            width: 18.0 * space.memberIds.take(4).length + 12,
            height: 28,
            child: Stack(children: [
              for (final (i, id) in space.memberIds.take(4).indexed)
                Positioned(left: 18.0 * i, child: MemberAvatar(name: space.nameOf(id), radius: 13)),
            ]),
          ),
        if (unread)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Badge(
              smallSize: 10,
              backgroundColor: cs.error,
              child: Icon(Icons.chat_bubble_outline_rounded, color: cs.onSurfaceVariant),
            ),
          ),
        if (openCount > 0)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Badge(label: Text('$openCount'), backgroundColor: color),
          ),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.space, required this.project, required this.index});

  final Space space;
  final Project project;
  final int index;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final color = Color(project.colorValue);
    return AppCard(
      margin: const EdgeInsets.fromLTRB(32, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ProjectScreen(spaceId: space.id, projectId: project.id))),
      child: Row(children: [
        ProgressRing(
          value: project.progress,
          size: 40,
          stroke: 4,
          color: color,
          child: Text('${(project.progress * 100).round()}',
              style: tt.labelSmall?.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(project.name, style: tt.titleSmall),
            Text(
              context.tr('tasksCount', {'done': '${project.doneCount}', 'total': '${project.taskCount}'}),
              style: tt.bodySmall,
            ),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded),
      ]),
    ).animate().fadeIn(duration: 240.ms, delay: (index.clamp(0, 10) * 30).ms);
  }
}

class ProjectFormResult {
  const ProjectFormResult(this.name, this.description, this.color);
  final String name;
  final String description;
  final int color;
}

/// Dijalog za naziv, opis i boju projekta.
Future<ProjectFormResult?> showProjectEditor(BuildContext context, {Project? project}) {
  final name = TextEditingController(text: project?.name ?? '');
  final desc = TextEditingController(text: project?.description ?? '');
  var color = project?.colorValue ?? appPalette[DateTime.now().millisecond % appPalette.length].toARGB32();
  return showDialog<ProjectFormResult>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(ctx.tr(project == null ? 'newProject' : 'editProject')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: ctx.tr('projectName')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: desc,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: ctx.tr('projectDescription')),
            ),
            const SizedBox(height: 16),
            ColorChoice(value: color, onChanged: (v) => setState(() => color = v)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              Navigator.pop(ctx, ProjectFormResult(name.text.trim(), desc.text.trim(), color));
            },
            child: Text(ctx.tr(project == null ? 'create' : 'save')),
          ),
        ],
      ),
    ),
  );
}

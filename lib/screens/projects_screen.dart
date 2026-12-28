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
import 'templates_screen.dart';

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  /// Izbor za dugme "+": novi projekat, nova grupa ili pridruživanje kodom.
  static Future<void> showAddSheet(BuildContext context) async {
    final data = context.read<AppData>();
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        Widget item(String value, IconData icon, String title, String hint) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              leading: CircleAvatar(
                radius: 22,
                backgroundColor: Theme.of(ctx).colorScheme.primaryContainer,
                child: Icon(icon, color: Theme.of(ctx).colorScheme.primary),
              ),
              title: Text(title, style: Theme.of(ctx).textTheme.titleMedium),
              subtitle: Text(hint),
              onTap: () => Navigator.pop(ctx, value),
            );
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            item('project', Icons.create_new_folder_rounded, ctx.tr('newProject'), ctx.tr('newProjectHint')),
            item('template', Icons.dashboard_customize_rounded, ctx.tr('fromTemplate'), ctx.tr('fromTemplateHint')),
            item('group', Icons.groups_rounded, ctx.tr('newGroup'), ctx.tr('newGroupHint')),
            item('join', Icons.vpn_key_rounded, ctx.tr('joinGroup'), ctx.tr('joinGroupHint')),
          ]),
        );
      },
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'project':
        final personal = data.personal;
        if (personal != null) await createProject(context, personal);
      case 'template':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TemplatesScreen()));
      case 'group':
        await createGroup(context);
      case 'join':
        await join(context);
    }
  }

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
      appBar: pageBar(context, context.tr('projects'), actions: [
        const SearchButton(),
        if (MediaQuery.sizeOf(context).width < 640) const ProfileButton(),
      ]),
      body: !data.loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                IntroText(context.tr('projectsIntro')),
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
                        icon: const Icon(Icons.groups_rounded),
                        label: Text(context.tr('newGroup')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => join(context),
                        icon: const Icon(Icons.vpn_key_outlined),
                        label: Text(context.tr('joinGroup')),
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
            Text(space.name, style: tt.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            // Članovi idu u drugi red, da naziv grupe ima cijelu širinu.
            Row(children: [
              if (!space.isPersonal) ...[
                SizedBox(
                  width: 14.0 * space.memberIds.take(4).length + 8,
                  height: 22,
                  child: Stack(children: [
                    for (final (i, id) in space.memberIds.take(4).indexed)
                      Positioned(left: 14.0 * i, child: MemberAvatar(name: space.nameOf(id), radius: 10)),
                  ]),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  space.isPersonal
                      ? context.tr('personal')
                      : context.tr('membersCount', {'n': '${space.memberIds.length}'}),
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ]),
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
    );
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
  // Donji list umjesto dijaloga: polja ostaju iznad tastature.
  return showModalBottomSheet<ProjectFormResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: StatefulBuilder(
        builder: (ctx, setState) {
          void save() {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(ctx, ProjectFormResult(name.text.trim(), desc.text.trim(), color));
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ctx.tr(project == null ? 'newProject' : 'editProject'),
                  style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: name,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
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
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(onPressed: save, child: Text(ctx.tr(project == null ? 'create' : 'save'))),
                ),
              ]),
            ]),
          );
        },
      ),
    ),
  );
}

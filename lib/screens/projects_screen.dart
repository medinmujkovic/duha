import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/project.dart';
import '../services/app_data.dart';
import '../services/settings_controller.dart';
import '../ui/app_icons.dart';
import '../ui/emoji_picker.dart';
import '../ui/helpers.dart';
import 'home_shell.dart';
import 'project_screen.dart';
import 'templates_screen.dart';

/// Svi projekti: Inbox, lični i podijeljeni projekti.
class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  /// Izbor za dugme "+": novi projekat, iz šablona ili pridruživanje kodom.
  static Future<void> showAddSheet(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              item('project', Icons.create_new_folder_rounded, ctx.tr('newProject'), ctx.tr('newProjectHint')),
              item('template', Icons.dashboard_customize_rounded, ctx.tr('fromTemplate'), ctx.tr('fromTemplateHint')),
              item('join', Icons.vpn_key_rounded, ctx.tr('joinProject'), ctx.tr('joinProjectHint')),
            ],
          ),
        );
      },
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'project':
        await createProject(context);
      case 'template':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TemplatesScreen()));
      case 'join':
        await join(context);
    }
  }

  static Future<void> createProject(BuildContext context) async {
    final r = await showProjectEditor(context);
    if (r == null || !context.mounted) return;
    final data = context.read<AppData>();
    try {
      final id = await data.repo.createProject(
        name: r.name,
        emoji: r.emoji,
        color: r.color,
        uid: data.uid,
        memberName: data.displayName,
      );
      if (!context.mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectScreen(projectId: id)));
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  static Future<void> join(BuildContext context) async {
    final code = await promptText(
      context,
      title: context.tr('joinProject'),
      label: context.tr('enterCode'),
      okLabel: context.tr('join'),
      capitalization: TextCapitalization.characters,
    );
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

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final inbox = data.inbox;
    final mine = data.realProjects.where((p) => !p.isShared).toList();
    final shared = data.sharedProjects;

    return Scaffold(
      appBar: pageBar(
        context,
        context.tr('projects'),
        actions: [const SearchButton(), if (MediaQuery.sizeOf(context).width < 640) const ProfileButton()],
      ),
      body: !data.loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                IntroText(context.tr('projectsIntro')),
                if (inbox != null) _ProjectCard(project: inbox),
                SectionHeader(context.tr('myProjects'), count: mine.length),
                for (final p in mine) _ProjectCard(project: p),
                if (mine.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 4),
                    child: Text(context.tr('noProjectsYet'), style: Theme.of(context).textTheme.bodyMedium),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, pagePadding, 0),
                  child: Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: () => createProject(context),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(context.tr('newProject')),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TemplatesScreen())),
                        icon: const Icon(Icons.dashboard_customize_outlined),
                        label: Text(context.tr('fromTemplate')),
                      ),
                    ],
                  ),
                ),
                SectionHeader(context.tr('sharedProjects'), count: shared.length),
                if (shared.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 0),
                    child: Text(context.tr('sharedHint'), style: Theme.of(context).textTheme.bodyMedium),
                  ),
                for (final p in shared) _ProjectCard(project: p),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, pagePadding, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => join(context),
                      icon: const Icon(Icons.vpn_key_outlined),
                      label: Text(context.tr('joinProject')),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project});

  final Project project;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final data = context.watch<AppData>();
    final settings = context.watch<SettingsController>();
    final color = Color(project.colorValue);
    final open = data.openIn(project.id).length;
    final unread =
        project.isShared && (data.lastMessageAt(project.id)?.isAfter(settings.chatSeen(project.id)) ?? false);

    final subtitle = project.isInbox
        ? context.tr('inboxHint')
        : project.isShared
        ? context.tr('membersCount', {'n': '${project.memberIds.length}'})
        : context.tr('personalProject');

    return AppCard(
      margin: const EdgeInsets.fromLTRB(16, 5, 16, 5),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      color: color.withValues(alpha: 0.07),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectScreen(projectId: project.id))),
      child: Row(
        children: [
          ProjectBadge(project: project, size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(projectName(context, project), style: tt.titleMedium),
                const SizedBox(height: 3),
                Row(
                  children: [
                    if (project.isShared) ...[
                      SizedBox(
                        width: 14.0 * project.memberIds.take(4).length + 8,
                        height: 22,
                        child: Stack(
                          children: [
                            for (final (i, id) in project.memberIds.take(4).indexed)
                              Positioned(
                                left: 14.0 * i,
                                child: MemberAvatar(name: project.nameOf(id), radius: 10),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(subtitle, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (unread)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Badge(
                smallSize: 10,
                backgroundColor: cs.error,
                child: Icon(AppIcons.chat, color: cs.onSurfaceVariant),
              ),
            ),
          if (!project.isInbox && (project.taskCount ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: ProgressRing(
                value: project.progress,
                size: 38,
                stroke: 4,
                color: color,
                child: Text(
                  '${(project.progress * 100).round()}',
                  style: tt.labelSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          if (project.isInbox && open > 0)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Badge(label: Text('$open'), backgroundColor: color),
            ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

class ProjectFormResult {
  const ProjectFormResult(this.name, this.emoji, this.color);
  final String name;
  final String emoji;
  final int color;
}

/// Naziv, emoji i boja projekta.
Future<ProjectFormResult?> showProjectEditor(BuildContext context, {Project? project}) {
  final name = TextEditingController(text: project?.name ?? '');
  var emoji = project?.emoji ?? '📁';
  var color = project?.colorValue ?? appPalette[DateTime.now().millisecond % appPalette.length].toARGB32();
  // Donji list umjesto dijaloga: polja ostaju iznad tastature.
  return showModalBottomSheet<ProjectFormResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: StatefulBuilder(
        builder: (ctx, setState) {
          void save() {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(ctx, ProjectFormResult(name.text.trim(), emoji, color));
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ctx.tr(project == null ? 'newProject' : 'editProject'), style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Tooltip(
                      message: ctx.tr('chooseEmoji'),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          final e = await pickEmoji(ctx, current: emoji);
                          if (e != null) setState(() => emoji = e);
                        },
                        child: Container(
                          width: 60,
                          height: 60,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Color(color).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Color(color).withValues(alpha: 0.5)),
                          ),
                          child: emoji.isEmpty
                              ? Icon(AppIcons.project, color: Color(color))
                              : Text(emoji, style: const TextStyle(fontSize: 30)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextField(
                        controller: name,
                        autofocus: project == null,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => save(),
                        decoration: InputDecoration(labelText: ctx.tr('projectName')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ColorChoice(value: color, onChanged: (v) => setState(() => color = v)),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(onPressed: save, child: Text(ctx.tr(project == null ? 'create' : 'save'))),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

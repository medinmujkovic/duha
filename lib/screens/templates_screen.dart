import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../logic/templates.dart';
import '../models/space.dart';
import '../services/app_data.dart';
import '../ui/helpers.dart';
import 'project_screen.dart';

/// Čuva postojeći projekat (naslove zadataka i razmak rokova) kao šablon.
Future<void> saveProjectAsTemplate(BuildContext context, String spaceId, Project project) async {
  final data = context.read<AppData>();
  final name = await promptText(context,
      title: context.tr('saveAsTemplate'), label: context.tr('templateName'), initial: project.name);
  if (name == null || name.isEmpty || !context.mounted) return;
  try {
    final tasks = await data.repo.projectTasks(spaceId, project.id);
    final dated = tasks.where((t) => t.dueDate != null).map((t) => TaskLogic.dayOf(t.dueDate!)).toList()..sort();
    final start = dated.isEmpty ? null : dated.first;
    final list = [
      for (final t in tasks)
        {
          'title': t.title,
          'priority': t.priority,
          'offsetDays': (t.dueDate == null || start == null) ? null : TaskLogic.dayOf(t.dueDate!).difference(start).inDays,
        },
    ];
    await data.repo.saveTemplate(data.uid, name, list);
    if (context.mounted) showSnack(context, context.tr('templateSaved', {'name': name}));
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(context.lang, e));
  }
}

/// Izbor šablona za novi projekat.
class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});

  Future<void> _use(BuildContext context, String name, List<Map<String, dynamic>> tasks, int color) async {
    final data = context.read<AppData>();
    final spaces = data.spaces.where((s) => s.isPersonal || s.memberIds.contains(data.uid)).toList();
    Space? target = data.personal;
    if (spaces.length > 1) {
      target = await showModalBottomSheet<Space>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(ctx.tr('templateWhere'), style: Theme.of(ctx).textTheme.titleLarge),
            ),
            for (final s in spaces)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(s.isPersonal ? Icons.person_rounded : Icons.groups_rounded),
                title: Text(s.name),
                onTap: () => Navigator.pop(ctx, s),
              ),
          ]),
        ),
      );
    }
    if (target == null || !context.mounted) return;
    try {
      final id = await data.repo.projectFromTemplate(target.id, data.uid, data.displayName, name, tasks, color: color);
      if (!context.mounted) return;
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => ProjectScreen(spaceId: target!.id, projectId: id)));
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final lang = context.lang;
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    Widget card(String name, int count, int color, VoidCallback onTap, {VoidCallback? onDelete}) => AppCard(
          onTap: onTap,
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: Color(color), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.dashboard_customize_rounded, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: tt.titleMedium),
                Text(context.tr('templateTasks', {'n': '$count'}),
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
            if (onDelete != null)
              IconButton(tooltip: context.tr('delete'), onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded)),
            const Icon(Icons.chevron_right_rounded),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('templates'))),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        IntroText(context.tr('templatesIntro')),
        if (data.templates.isNotEmpty) SectionHeader(context.tr('myTemplates'), count: data.templates.length),
        for (final t in data.templates)
          card(
            (t['name'] ?? '').toString(),
            ((t['tasks'] as List?) ?? const []).length,
            0xFF5C6BC0,
            () => _use(context, (t['name'] ?? '').toString(),
                [for (final x in (t['tasks'] as List?) ?? const []) Map<String, dynamic>.from(x as Map)], 0xFF5C6BC0),
            onDelete: () async {
              if (await confirm(context, context.tr('deleteTemplate'), okLabel: context.tr('delete'), danger: true) &&
                  context.mounted) {
                fire(context, () => data.repo.deleteTemplate(data.uid, t['id'].toString()));
              }
            },
          ),
        SectionHeader(context.tr('builtInTemplates'), count: builtInTemplates.length),
        for (final t in builtInTemplates)
          card(t.nameIn(lang), t.tasks.length, t.color,
              () => _use(context, t.nameIn(lang), [for (final x in t.tasks) x.toMap(lang)], t.color)),
      ]),
    );
  }
}

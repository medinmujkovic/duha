import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../logic/templates.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/helpers.dart';
import 'project_screen.dart';

/// Čuva postojeći projekat (sekcije, naslove zadataka i razmak rokova) kao šablon.
Future<void> saveProjectAsTemplate(BuildContext context, Project project) async {
  final data = context.read<AppData>();
  final name = await promptText(
    context,
    title: context.tr('saveAsTemplate'),
    label: context.tr('templateName'),
    initial: project.name,
  );
  if (name == null || name.isEmpty || !context.mounted) return;
  try {
    // Samo glavni zadaci; podzadaci ostaju u projektu.
    final tasks = (await data.repo.allTasks(project.id)).where((t) => t.parentId == null).toList();
    final dated = tasks.where((t) => t.dueDate != null).map((t) => TaskLogic.dayOf(t.dueDate!)).toList()..sort();
    final start = dated.isEmpty ? null : dated.first;
    final list = [
      for (final t in tasks)
        {
          'title': t.title,
          'priority': t.priority,
          'section': project.sectionById(t.sectionId)?.name,
          'offsetDays': (t.dueDate == null || start == null)
              ? null
              : TaskLogic.dayOf(t.dueDate!).difference(start).inDays,
        },
    ];
    await data.repo.saveTemplate(
      data.uid,
      name,
      list,
      sections: [for (final s in project.sections) s.name],
      emoji: project.emoji,
    );
    if (context.mounted) showSnack(context, context.tr('templateSaved', {'name': name}));
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(context.lang, e));
  }
}

/// Izbor šablona za novi projekat.
class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});

  /// Pravi novi projekat iz šablona i otvara ga.
  Future<void> _use(
    BuildContext context, {
    required String name,
    required String emoji,
    required int color,
    required List<String> sections,
    required List<Map<String, dynamic>> tasks,
  }) async {
    final data = context.read<AppData>();
    final today = TaskLogic.dayOf(DateTime.now());
    final items = [
      for (final t in tasks)
        TaskItem(
          id: '',
          projectId: '',
          // Naziv sekcije; createProject ga zamijeni pravim ID-om.
          sectionId: t['section'] as String?,
          title: (t['title'] ?? '').toString(),
          priority: (t['priority'] as num?)?.toInt() ?? 1,
          dueDate: (t['offsetDays'] as num?) == null
              ? null
              : DateTime(today.year, today.month, today.day + (t['offsetDays'] as num).toInt()),
          assigneeIds: [data.uid],
          createdBy: data.uid,
        ),
    ];
    try {
      final id = await data.repo.createProject(
        name: name,
        emoji: emoji,
        color: color,
        uid: data.uid,
        memberName: data.displayName,
        sections: sections,
        tasks: items,
      );
      if (!context.mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ProjectScreen(projectId: id)));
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

    Widget card(String name, String emoji, int count, int color, VoidCallback onTap, {VoidCallback? onDelete}) =>
        AppCard(
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color(color).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Color(color).withValues(alpha: 0.45)),
                ),
                child: Text(emoji.isEmpty ? '📋' : emoji, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: tt.titleMedium),
                    Text(
                      context.tr('templateTasks', {'n': '$count'}),
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: context.tr('delete'),
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('templates'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          IntroText(context.tr('templatesIntro')),
          if (data.templates.isNotEmpty) SectionHeader(context.tr('myTemplates'), count: data.templates.length),
          for (final t in data.templates)
            card(
              (t['name'] ?? '').toString(),
              (t['emoji'] ?? '').toString(),
              ((t['tasks'] as List?) ?? const []).length,
              0xFF5C6BC0,
              () => _use(
                context,
                name: (t['name'] ?? '').toString(),
                emoji: (t['emoji'] ?? '').toString(),
                color: 0xFF5C6BC0,
                sections: [for (final x in (t['sections'] as List?) ?? const []) x.toString()],
                tasks: [for (final x in (t['tasks'] as List?) ?? const []) Map<String, dynamic>.from(x as Map)],
              ),
              onDelete: () async {
                if (await confirm(context, context.tr('deleteTemplate'), okLabel: context.tr('delete'), danger: true) &&
                    context.mounted) {
                  fire(context, () => data.repo.deleteTemplate(data.uid, t['id'].toString()));
                }
              },
            ),
          SectionHeader(context.tr('builtInTemplates'), count: builtInTemplates.length),
          for (final t in builtInTemplates)
            card(
              t.nameIn(lang),
              t.emoji,
              t.tasks.length,
              t.color,
              () => _use(
                context,
                name: t.nameIn(lang),
                emoji: t.emoji,
                color: t.color,
                sections: const [],
                tasks: [for (final x in t.tasks) x.toMap(lang)],
              ),
            ),
        ],
      ),
    );
  }
}

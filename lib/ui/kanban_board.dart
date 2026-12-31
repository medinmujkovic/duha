import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../logic/task_tree.dart';
import '../models/project.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import 'helpers.dart';
import 'quick_add.dart';
import 'task_tile.dart';

/// Ploča: jedna kolona po sekciji projekta (i kolona bez sekcije).
/// Zadatak se premješta dugim pritiskom i povlačenjem u drugu kolonu.
class KanbanBoard extends StatelessWidget {
  const KanbanBoard({super.key, required this.project, required this.open});

  final Project project;
  final List<TaskItem> open;

  @override
  Widget build(BuildContext context) {
    final tree = TaskTree(open);
    final roots = open.where(tree.isRoot).toList()..sort(TaskLogic.compare);
    // Kolona "Bez sekcije" se vidi samo kad u njoj ima zadataka (ili sekcija još nema).
    final hasUnsectioned = roots.any((t) => project.sectionById(t.sectionId) == null);
    final columns = <(String?, String)>[
      if (hasUnsectioned || project.sections.isEmpty) (null, context.tr('noSection')),
      for (final s in project.sections) (s.id, s.name),
    ];
    final width = MediaQuery.sizeOf(context).width;
    final colWidth = width < 700 ? width * 0.84 : 340.0;
    final repo = context.read<AppData>().repo;

    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 100),
      children: [
        for (final (sectionId, label) in columns)
          SizedBox(
            width: colWidth,
            child: DragTarget<TaskItem>(
              onWillAcceptWithDetails: (d) => project.sectionById(d.data.sectionId)?.id != sectionId,
              onAcceptWithDetails: (d) => fire(context, () => repo.setSection(d.data, sectionId)),
              builder: (context, candidates, _) {
                final cs = Theme.of(context).colorScheme;
                final tasks = roots.where((t) => (project.sectionById(t.sectionId)?.id) == sectionId).toList();
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: candidates.isNotEmpty
                        ? cs.primaryContainer.withValues(alpha: 0.55)
                        : cs.surfaceContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        label,
                        count: tasks.length,
                        padding: const EdgeInsets.fromLTRB(16, 16, 4, 4),
                        trailing: IconButton(
                          tooltip: context.tr('addTaskToSection'),
                          icon: const Icon(Icons.add_rounded),
                          onPressed: () => showQuickAdd(context, projectId: project.id, sectionId: sectionId),
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.only(bottom: 16),
                          children: [
                            for (final t in tasks)
                              LongPressDraggable<TaskItem>(
                                data: t,
                                feedback: Material(
                                  color: Colors.transparent,
                                  child: SizedBox(
                                    width: colWidth - 12,
                                    child: Transform.rotate(
                                      angle: -0.02,
                                      child: TaskTile(task: t, project: project),
                                    ),
                                  ),
                                ),
                                childWhenDragging: Opacity(
                                  opacity: 0.3,
                                  child: TaskTile(task: t, project: project),
                                ),
                                child: TaskTile(task: t, project: project),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

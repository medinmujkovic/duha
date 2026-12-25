import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../models/space.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import 'helpers.dart';
import 'task_tile.dart';

/// Tabla s tri kolone. Zadatak se premješta dugim pritiskom i povlačenjem.
/// Prebacivanje u "Završeno" je isto kao označavanje (kod zajedničkog
/// zadatka označava se samo vaš dio).
class KanbanBoard extends StatelessWidget {
  const KanbanBoard({super.key, required this.space, required this.open, required this.done});

  final Space space;
  final List<TaskItem> open;
  final List<TaskItem> done;

  void _drop(BuildContext context, TaskItem t, TaskStatus target) {
    final data = context.read<AppData>();
    if (t.status == target) return;
    if (target == TaskStatus.done || t.isDone) {
      TaskTile.toggle(context, t);
      return;
    }
    final canMove = TaskLogic.canToggle(t, data.uid) ||
        t.createdBy == data.uid ||
        space.canManage(data.uid) ||
        space.isPersonal;
    if (!canMove) {
      showSnack(context, context.tr('notAllowed'));
      return;
    }
    fire(context, () => data.repo.setStatus(t, target));
  }

  @override
  Widget build(BuildContext context) {
    final columns = [
      (TaskStatus.todo, context.tr('statusTodo'), open.where((t) => t.status == TaskStatus.todo).toList()),
      (TaskStatus.inProgress, context.tr('statusInProgress'),
          open.where((t) => t.status == TaskStatus.inProgress).toList()),
      (TaskStatus.done, context.tr('statusDone'), done),
    ];
    final width = MediaQuery.sizeOf(context).width;
    final colWidth = width < 700 ? width * 0.84 : 340.0;

    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 100),
      children: [
        for (final (status, label, tasks) in columns)
          SizedBox(
            width: colWidth,
            child: DragTarget<TaskItem>(
              onWillAcceptWithDetails: (d) => d.data.status != status,
              onAcceptWithDetails: (d) => _drop(context, d.data, status),
              builder: (context, candidates, _) {
                final cs = Theme.of(context).colorScheme;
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
                      SectionHeader(label, count: tasks.length),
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
                                      child: TaskTile(task: t, space: space),
                                    ),
                                  ),
                                ),
                                childWhenDragging:
                                    Opacity(opacity: 0.3, child: TaskTile(task: t, space: space)),
                                child: TaskTile(task: t, space: space),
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

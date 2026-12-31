import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../services/app_data.dart';
import 'helpers.dart';

/// Plan dana: korisnik izabere zadatke koje danas zaista radi.
Future<void> showDayPlanner(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const _Planner(),
);

class _Planner extends StatefulWidget {
  const _Planner();

  @override
  State<_Planner> createState() => _PlannerState();
}

class _PlannerState extends State<_Planner> {
  late final Set<String> _picked = {...context.read<AppData>().myDayKeys};

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final week = TaskLogic.dayOf(now).add(const Duration(days: 8));
    // Prijedlozi: sve što kasni ili je za danas, bez roka, pa narednih 7 dana.
    final candidates = data.myTasks.where((t) => t.dueDate == null || t.dueDate!.isBefore(week)).toList()
      ..sort((a, b) {
        final da = a.dueDate ?? DateTime(2100), db = b.dueDate ?? DateTime(2100);
        return da.compareTo(db);
      });

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('planDay'), style: tt.headlineSmall),
                const SizedBox(height: 6),
                Text(context.tr('planDayHint'), style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          Expanded(
            child: candidates.isEmpty
                ? EmptyState(icon: Icons.wb_sunny_rounded, text: context.tr('planNothing'))
                : ListView(
                    controller: scroll,
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    children: [
                      for (final t in candidates)
                        CheckboxListTile(
                          value: _picked.contains(AppData.taskKey(t)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(t.title),
                          subtitle: Text(
                            [
                              if (t.dueDate != null) formatDue(context, t.dueDate!, t.hasDueTime),
                              if (data.projectById(t.projectId)?.isInbox == false) data.projectById(t.projectId)!.name,
                            ].join(', '),
                            style: TextStyle(color: TaskLogic.isOverdue(t, now) ? cs.error : cs.onSurfaceVariant),
                          ),
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            setState(
                              () => v == true ? _picked.add(AppData.taskKey(t)) : _picked.remove(AppData.taskKey(t)),
                            );
                          },
                        ),
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  if (_picked.isNotEmpty)
                    Expanded(
                      child: OutlinedButton(onPressed: () => setState(_picked.clear), child: Text(context.tr('clear'))),
                    ),
                  if (_picked.isNotEmpty) const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () {
                        final chosen = data.allOpenTasks.where((t) => _picked.contains(AppData.taskKey(t)));
                        fire(context, () => data.setMyDay(chosen));
                        Navigator.pop(context);
                      },
                      child: Text(context.tr('planSave', {'n': '${_picked.length}'})),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

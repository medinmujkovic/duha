import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/habit_widgets.dart';
import '../ui/helpers.dart';
import '../ui/task_tile.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  late DateTime _selected;
  bool _agenda = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selected = TaskLogic.dayOf(now);
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final tasks = data.myTasks.where((t) => t.dueDate != null).toList();
    final byDay = <DateTime, List<TaskItem>>{};
    for (final t in tasks) {
      byDay.putIfAbsent(TaskLogic.dayOf(t.dueDate!), () => []).add(t);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('calendar')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(context.tr('month'))),
                ButtonSegment(value: true, label: Text(context.tr('agenda'))),
              ],
              selected: {_agenda},
              onSelectionChanged: (v) => setState(() => _agenda = v.first),
            ),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _agenda ? _buildAgenda(context, byDay) : _buildMonth(context, byDay),
      ),
    );
  }

  Widget _buildAgenda(BuildContext context, Map<DateTime, List<TaskItem>> byDay) {
    final data = context.read<AppData>();
    final today = TaskLogic.dayOf(DateTime.now());
    final end = today.add(const Duration(days: 15));
    final days = byDay.keys.where((d) => !d.isBefore(today) && d.isBefore(end)).toList()..sort();
    if (days.isEmpty) {
      return EmptyState(key: const ValueKey('a'), icon: Icons.event_available_rounded, text: context.tr('upcomingEmpty'));
    }
    var i = 0;
    return ListView(
      key: const ValueKey('agenda'),
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        for (final d in days) ...[
          SectionHeader(formatDayHeader(context, d), count: byDay[d]!.length),
          for (final t in byDay[d]!)
            TaskTile(task: t, space: data.spaceById(t.spaceId), showSpace: true, index: i++),
        ],
      ],
    );
  }

  Widget _buildMonth(BuildContext context, Map<DateTime, List<TaskItem>> byDay) {
    final data = context.read<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final first = _month;
    final lead = first.weekday - 1;
    final daysInMonth = DateTime(first.year, first.month + 1, 0).day;
    final cells = ((lead + daysInMonth) / 7).ceil() * 7;
    final today = TaskLogic.dayOf(DateTime.now());
    final selectedTasks = byDay[_selected] ?? const <TaskItem>[];
    final title = DateFormat('LLLL y', context.lang).format(first);

    return ListView(
      key: const ValueKey('month'),
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
          child: Row(children: [
            Expanded(child: Text(title[0].toUpperCase() + title.substring(1), style: tt.titleLarge)),
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
            ),
            TextButton(
              onPressed: () => setState(() {
                _month = DateTime(today.year, today.month);
                _selected = today;
              }),
              child: Text(context.tr('today')),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final k in weekdayKeys)
              Expanded(
                child: Center(
                  child: Text(context.tr(k), style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() < 200) return;
              setState(() => _month = DateTime(_month.year, _month.month + (v < 0 ? 1 : -1)));
            },
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cells,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1,
              ),
              itemBuilder: (context, i) {
                final dayNum = i - lead + 1;
                if (dayNum < 1 || dayNum > daysInMonth) return const SizedBox();
                final d = DateTime(first.year, first.month, dayNum);
                final list = byDay[d] ?? const <TaskItem>[];
                final sel = d == _selected;
                final isToday = d == today;
                final late = list.any((t) => TaskLogic.isOverdue(t, DateTime.now()));
                return Padding(
                  padding: const EdgeInsets.all(3),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _selected = d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: BoxDecoration(
                        color: sel ? cs.primary : (isToday ? cs.primaryContainer : null),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('$dayNum',
                            style: tt.bodyMedium?.copyWith(
                              fontWeight: isToday || sel ? FontWeight.w800 : FontWeight.w500,
                              color: sel ? cs.onPrimary : null,
                            )),
                        const SizedBox(height: 3),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          for (final t in list.take(3))
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: sel ? cs.onPrimary : (late ? cs.error : priorityColor(t.priority, cs)),
                              ),
                            ),
                        ]),
                      ]),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        SectionHeader(formatDayHeader(context, _selected), count: selectedTasks.length),
        if (selectedTasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Text(context.tr('dayEmpty'), style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          ),
        for (final (i, t) in selectedTasks.indexed)
          TaskTile(task: t, space: data.spaceById(t.spaceId), showSpace: true, index: i),
      ],
    );
  }
}

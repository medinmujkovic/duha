import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import 'app_icons.dart';
import 'helpers.dart';
import 'quick_add.dart';
import 'task_tile.dart';

/// Dan po satima: zadaci s vremenom stoje na svom satu, visina bloka je
/// trajanje (kraj, procjena ili 30 minuta). Zadaci bez vremena su gore.
/// Dodir na prazan sat dodaje zadatak u to vrijeme.
class DayTimeline extends StatefulWidget {
  const DayTimeline({super.key, required this.day, required this.tasks});

  final DateTime day;
  final List<TaskItem> tasks;

  static const hourHeight = 60.0;
  static const _gutter = 52.0;

  /// Početak i kraj zadatka unutar datog dana (za višednevne termine).
  static (DateTime, DateTime)? slotOf(TaskItem t, DateTime day) {
    final due = t.dueDate;
    if (due == null || !t.hasDueTime) return null;
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final length = t.endDate != null && t.endDate!.isAfter(due)
        ? t.endDate!.difference(due)
        : Duration(minutes: t.estimateMinutes > 0 ? t.estimateMinutes : 30);
    var start = due;
    var end = due.add(length);
    if (end.isBefore(dayStart) || !start.isBefore(dayEnd)) return null;
    if (start.isBefore(dayStart)) start = dayStart;
    if (end.isAfter(dayEnd)) end = dayEnd;
    if (end.difference(start).inMinutes < 20) end = start.add(const Duration(minutes: 20));
    return (start, end);
  }

  /// Raspored u kolone kad se termini preklapaju: (kolona, broj kolona).
  static Map<TaskItem, (int, int)> columns(List<(TaskItem, DateTime, DateTime)> slots) {
    final out = <TaskItem, (int, int)>{};
    final sorted = [...slots]..sort((a, b) => a.$2.compareTo(b.$2));
    var group = <(TaskItem, DateTime, DateTime, int)>[];
    var groupEnd = DateTime(0);
    void flush() {
      final n = group.fold<int>(0, (m, e) => e.$4 + 1 > m ? e.$4 + 1 : m);
      for (final e in group) {
        out[e.$1] = (e.$4, n);
      }
      group = [];
    }

    for (final s in sorted) {
      if (group.isNotEmpty && !s.$2.isBefore(groupEnd)) flush();
      final used = {
        for (final e in group)
          if (e.$3.isAfter(s.$2)) e.$4,
      };
      var col = 0;
      while (used.contains(col)) {
        col++;
      }
      group.add((s.$1, s.$2, s.$3, col));
      if (s.$3.isAfter(groupEnd)) groupEnd = s.$3;
    }
    flush();
    return out;
  }

  @override
  State<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends State<DayTimeline> {
  late final ScrollController _scroll;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final isToday = TaskLogic.dayOf(now) == TaskLogic.dayOf(widget.day);
    final firstTimed = widget.tasks
        .map((t) => DayTimeline.slotOf(t, widget.day)?.$1)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (m, d) => m == null || d.isBefore(m) ? d : m);
    final hour = isToday ? now.hour - 1 : (firstTimed?.hour ?? 8) - 1;
    _scroll = ScrollController(initialScrollOffset: (hour.clamp(0, 20)) * DayTimeline.hourHeight);
    // Linija "sada" se pomjera svake minute.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final day = widget.day;
    final allDay = <TaskItem>[];
    final slots = <(TaskItem, DateTime, DateTime)>[];
    for (final t in widget.tasks) {
      final s = DayTimeline.slotOf(t, day);
      s == null ? allDay.add(t) : slots.add((t, s.$1, s.$2));
    }
    final cols = DayTimeline.columns(slots);
    final now = DateTime.now();
    final isToday = TaskLogic.dayOf(now) == TaskLogic.dayOf(day);
    const h = DayTimeline.hourHeight;
    final loc = MaterialLocalizations.of(context);

    double y(DateTime d) => (d.hour + d.minute / 60) * h;

    return Column(
      children: [
        if (allDay.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(pagePadding, 6, pagePadding, 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cs.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('allDay'), style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final t in allDay) _AllDayChip(task: t, color: _colorOf(data, t, cs))],
                ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            child: SizedBox(
              // Prostor ispod zadnjeg sata za donji meni.
              height: 24 * h + 110,
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = box.maxWidth - DayTimeline._gutter - 12;
                  return Stack(
                    children: [
                      // Sati i linije
                      for (var i = 0; i < 24; i++)
                        Positioned(
                          top: i * h,
                          left: 0,
                          right: 0,
                          height: h,
                          child: InkWell(
                            onTap: () => showQuickAdd(context, initialDue: DateTime(day.year, day.month, day.day, i)),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: DayTimeline._gutter,
                                  child: Transform.translate(
                                    offset: const Offset(0, -8),
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Text(
                                        i == 0
                                            ? ''
                                            : loc.formatTimeOfDay(
                                                TimeOfDay(hour: i, minute: 0),
                                                alwaysUse24HourFormat: true,
                                              ),
                                        textAlign: TextAlign.right,
                                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border(top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6))),
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Zadaci
                      for (final (t, start, end) in slots)
                        Positioned(
                          top: y(start) + 1,
                          height: (y(end) - y(start) - 2).clamp(18, 24 * h),
                          left: DayTimeline._gutter + 2 + width * cols[t]!.$1 / cols[t]!.$2,
                          width: width / cols[t]!.$2 - 3,
                          child: _Block(task: t, start: start, end: end, color: _colorOf(data, t, cs)),
                        ),
                      // Sada
                      if (isToday)
                        Positioned(
                          top: y(now) - 5,
                          left: DayTimeline._gutter - 5,
                          right: 0,
                          child: IgnorePointer(
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(color: cs.error, shape: BoxShape.circle),
                                ),
                                Expanded(child: Container(height: 2, color: cs.error)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  static Color _colorOf(AppData data, TaskItem t, ColorScheme cs) {
    final p = data.projectById(t.projectId);
    if (p == null || p.isInbox) return priorityColor(t.priority, cs);
    return Color(p.colorValue);
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.task, required this.start, required this.end, required this.color});

  final TaskItem task;
  final DateTime start;
  final DateTime end;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final short = end.difference(start).inMinutes < 45;
    final done = task.isDone;
    return Material(
      color: Color.alphaBlend(color.withValues(alpha: done ? 0.08 : 0.18), cs.surface),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => TaskTile.open(context, task),
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 4)),
          ),
          padding: const EdgeInsets.fromLTRB(8, 3, 6, 3),
          child: short
              ? Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: tt.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                    Text(formatTime(context, start), style: tt.labelSmall),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.fade,
                      style: tt.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    Text('${formatTime(context, start)}–${formatTime(context, end)}', style: tt.labelSmall),
                  ],
                ),
        ),
      ),
    );
  }
}

class _AllDayChip extends StatelessWidget {
  const _AllDayChip({required this.task, required this.color});

  final TaskItem task;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final late = TaskLogic.isOverdue(task, DateTime.now());
    return ActionChip(
      avatar: Icon(task.endDate != null ? AppIcons.duration : AppIcons.due, size: 16, color: late ? cs.error : color),
      label: Text(task.title),
      side: BorderSide(color: color.withValues(alpha: 0.5)),
      backgroundColor: color.withValues(alpha: 0.10),
      onPressed: () => TaskTile.open(context, task),
    );
  }
}

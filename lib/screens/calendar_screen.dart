import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/calendar_export.dart';
import '../ui/day_timeline.dart';
import '../ui/habit_widgets.dart';
import '../ui/helpers.dart';
import '../ui/task_tile.dart';
import 'home_shell.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  late DateTime _selected;

  /// Sklopljen kalendar pokazuje jednu sedmicu, raširen cijeli mjesec.
  bool _expanded = false;

  /// Prikaz dana po satima umjesto liste.
  bool _dayView = false;

  static const _listDays = 30;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selected = TaskLogic.dayOf(now);
  }

  void _select(DateTime d) => setState(() {
    _selected = d;
    _month = DateTime(d.year, d.month);
  });

  void _shift(int dir) => setState(() {
    if (_expanded) {
      _month = DateTime(_month.year, _month.month + dir);
      _selected = DateTime(_month.year, _month.month, 1);
      final today = TaskLogic.dayOf(DateTime.now());
      if (today.year == _month.year && today.month == _month.month) _selected = today;
    } else {
      _selected = _selected.add(Duration(days: 7 * dir));
      _month = DateTime(_selected.year, _selected.month);
    }
  });

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final tasks = data.myTasks.where((t) => t.dueDate != null).toList();
    final byDay = <DateTime, List<TaskItem>>{};
    for (final t in tasks) {
      // Višednevni zadatak se vidi na svakom danu svog trajanja.
      for (final d in TaskLogic.daysOf(t)) {
        byDay.putIfAbsent(d, () => []).add(t);
      }
    }
    final today = TaskLogic.dayOf(DateTime.now());
    final title = DateFormat('LLLL y', context.lang).format(_month);

    // Lista ispod kalendara: izabrani dan, pa svi naredni dani sa zadacima.
    final end = _selected.add(const Duration(days: _listDays));
    final later = byDay.keys.where((d) => d.isAfter(_selected) && d.isBefore(end)).toList()..sort();
    final overdue = _selected == today
        ? data.myTasks
              .where((t) => TaskLogic.isOverdue(t, DateTime.now()) && !TaskLogic.isDueToday(t, DateTime.now()))
              .toList()
        : const <TaskItem>[];

    final Widget viewSwitch = IconSwitch(
      value: _dayView,
      onChanged: (v) => setState(() => _dayView = v),
      off: (Icons.view_agenda_outlined, context.tr('agendaView')),
      on: (Icons.view_day_outlined, context.tr('dayView')),
    );
    final actions = <Widget>[
      viewSwitch,
      PopupMenuButton<String>(
        tooltip: context.tr('more'),
        onSelected: (v) => v == 'export' ? exportCalendar(context) : SearchButton.open(context),
        itemBuilder: (ctx) => [
          PopupMenuItem(
            value: 'search',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.search_rounded),
              title: Text(ctx.tr('search')),
            ),
          ),
          PopupMenuItem(
            value: 'export',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.ios_share_rounded),
              title: Text(ctx.tr('exportCalendar')),
            ),
          ),
        ],
      ),
    ];
    final Widget header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FitText(title[0].toUpperCase() + title.substring(1), style: tt.titleLarge),
            ),
          ),
          IconButton(
            tooltip: context.tr('previous'),
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => _shift(-1),
          ),
          TextButton(onPressed: () => _select(today), child: Text(context.tr('today'))),
          IconButton(
            tooltip: context.tr('next'),
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => _shift(1),
          ),
        ],
      ),
    );
    final Widget grid = GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 200) return;
        _shift(v < 0 ? 1 : -1);
      },
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 200) return;
        setState(() => _expanded = v > 0);
      },
      child: AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _grid(context, byDay, today),
      ),
    );
    final Widget expander = Center(
      child: IconButton(
        tooltip: context.tr(_expanded ? 'showWeek' : 'showMonth'),
        visualDensity: VisualDensity.compact,
        icon: AnimatedRotation(
          turns: _expanded ? 0.5 : 0,
          duration: const Duration(milliseconds: 260),
          child: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
        onPressed: () => setState(() => _expanded = !_expanded),
      ),
    );

    if (_dayView) {
      return Scaffold(
        appBar: pageBar(context, context.tr('calendar'), icon: Icons.calendar_month_rounded, actions: actions),
        body: Column(
          children: [
            header,
            grid,
            expander,
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(formatDayHeader(context, _selected), style: tt.titleSmall),
              ),
            ),
            Expanded(
              child: DayTimeline(key: ValueKey(_selected), day: _selected, tasks: byDay[_selected] ?? const []),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: pageBar(context, context.tr('calendar'), icon: Icons.calendar_month_rounded, actions: actions),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: header),
          SliverToBoxAdapter(child: grid),
          SliverToBoxAdapter(child: expander),
          if (overdue.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionHeader(context.tr('overdue'), count: overdue.length, color: cs.error),
            ),
            SliverList.list(
              children: [
                for (final t in overdue)
                  TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
              ],
            ),
          ],
          SliverToBoxAdapter(
            child: SectionHeader(formatDayHeader(context, _selected), count: (byDay[_selected] ?? const []).length),
          ),
          if ((byDay[_selected] ?? const []).isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: Text(context.tr('dayEmpty'), style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              ),
            ),
          SliverList.list(
            children: [
              for (final t in byDay[_selected] ?? const <TaskItem>[])
                TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
              for (final d in later) ...[
                SectionHeader(formatDayHeader(context, d), count: byDay[d]!.length),
                for (final t in byDay[d]!)
                  TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
              ],
              if (later.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Text(
                    context.tr('upcomingEmpty'),
                    textAlign: TextAlign.center,
                    style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 120),
            ],
          ),
        ],
      ),
    );
  }

  /// Sedmica ili mjesec; dan se bira dodirom.
  Widget _grid(BuildContext context, Map<DateTime, List<TaskItem>> byDay, DateTime today) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final List<DateTime?> days;
    if (_expanded) {
      final first = _month;
      final lead = first.weekday - 1;
      final count = DateTime(first.year, first.month + 1, 0).day;
      final cells = ((lead + count) / 7).ceil() * 7;
      days = [
        for (var i = 0; i < cells; i++)
          (i - lead + 1 < 1 || i - lead + 1 > count) ? null : DateTime(first.year, first.month, i - lead + 1),
      ];
    } else {
      final monday = _selected.subtract(Duration(days: _selected.weekday - 1));
      days = [for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i)];
    }

    Widget cell(DateTime? d) {
      if (d == null) return const SizedBox();
      final list = byDay[d] ?? const <TaskItem>[];
      final sel = d == _selected;
      final isToday = d == today;
      final late = list.any((t) => TaskLogic.isOverdue(t, DateTime.now()));
      final outside = !_expanded && d.month != _month.month;
      return Padding(
        padding: const EdgeInsets.all(3),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _select(d),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: sel ? cs.primary : (isToday ? cs.primaryContainer : null),
              borderRadius: BorderRadius.circular(14),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${d.day}',
                    style: tt.bodyLarge?.copyWith(
                      fontWeight: isToday || sel ? FontWeight.w800 : FontWeight.w500,
                      color: sel ? cs.onPrimary : (outside ? cs.onSurfaceVariant : null),
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 5,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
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
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      key: ValueKey(_expanded),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Row(
            children: [
              for (final k in weekdayKeys)
                Expanded(
                  child: Center(
                    child: Text(context.tr(k), style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var r = 0; r < days.length; r += 7)
            Row(
              children: [
                for (final d in days.sublist(r, r + 7)) Expanded(child: AspectRatio(aspectRatio: 1, child: cell(d))),
              ],
            ),
        ],
      ),
    );
  }
}

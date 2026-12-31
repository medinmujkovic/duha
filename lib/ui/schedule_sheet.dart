import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/task.dart';
import 'app_icons.dart';
import 'habit_widgets.dart' show weekdayKeys;
import 'helpers.dart';

/// Podsjetnici koje korisnik može izabrati (minute prije roka).
const reminderChoices = [0, 5, 15, 30, 60, 120, 1440, 2880];

/// Raspored zadatka: rok, vrijeme, kraj, ponavljanje i podsjetnici.
/// Bira se u jednom prozoru, umjesto u pet odvojenih.
@immutable
class Schedule {
  const Schedule({
    this.due,
    this.hasTime = false,
    this.end,
    this.recurrence = Recurrence.none,
    this.every = 2,
    this.repeatDays = const [],
    this.reminders = const [],
  });

  factory Schedule.of(TaskItem t) => Schedule(
    due: t.dueDate,
    hasTime: t.hasDueTime,
    end: t.endDate,
    recurrence: t.recurrence,
    every: t.repeatEvery < 2 ? 2 : t.repeatEvery,
    repeatDays: t.repeatDays,
    reminders: t.reminders,
  );

  final DateTime? due;
  final bool hasTime;
  final DateTime? end;
  final Recurrence recurrence;
  final int every;
  final List<int> repeatDays;
  final List<int> reminders;

  static const none = Schedule();

  bool get isEmpty => due == null;

  /// Primjenjuje raspored na zadatak.
  TaskItem applyTo(TaskItem t) => t.copyWith(
    dueDate: due,
    clearDueDate: due == null,
    hasDueTime: due != null && hasTime,
    endDate: due == null ? null : end,
    clearEndDate: due == null || end == null,
    recurrence: due == null ? Recurrence.none : recurrence,
    repeatEvery: recurrence == Recurrence.interval ? every : 1,
    repeatDays: recurrence == Recurrence.days ? repeatDays : const [],
    reminders: due == null ? const [] : reminders,
  );

  Schedule copyWith({
    DateTime? Function()? due,
    bool? hasTime,
    DateTime? Function()? end,
    Recurrence? recurrence,
    int? every,
    List<int>? repeatDays,
    List<int>? reminders,
  }) => Schedule(
    due: due == null ? this.due : due(),
    hasTime: hasTime ?? this.hasTime,
    end: end == null ? this.end : end(),
    recurrence: recurrence ?? this.recurrence,
    every: every ?? this.every,
    repeatDays: repeatDays ?? this.repeatDays,
    reminders: reminders ?? this.reminders,
  );

  /// Kratak opis za dugme, npr. "Sutra 09:00, svaki dan".
  String label(BuildContext context) {
    final d = due;
    if (d == null) return context.tr('noDueDate');
    final parts = [formatDue(context, d, hasTime)];
    if (end != null) parts.first = '${parts.first} – ${_endLabel(context, d, end!, hasTime)}';
    if (recurrence != Recurrence.none) {
      parts.add(recurrenceLabel(context, recurrence, every: every, days: repeatDays).toLowerCase());
    }
    return parts.join(', ');
  }

  static String _endLabel(BuildContext context, DateTime start, DateTime end, bool hasTime) {
    final sameDay = start.year == end.year && start.month == end.month && start.day == end.day;
    if (sameDay && hasTime) return MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(end));
    return formatDue(context, end, hasTime);
  }
}

/// Otvara prozor za raspored. Vraća null ako je korisnik odustao.
Future<Schedule?> showScheduleSheet(BuildContext context, Schedule initial) {
  return showModalBottomSheet<Schedule>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ScheduleSheet(initial: initial),
  );
}

class _ScheduleSheet extends StatefulWidget {
  const _ScheduleSheet({required this.initial});

  final Schedule initial;

  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  late Schedule _s = widget.initial;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Postavlja datum početka, čuva vrijeme i pomjera kraj zajedno s početkom.
  void _setDate(DateTime? day) {
    setState(() {
      if (day == null) {
        _s = Schedule.none;
        return;
      }
      final old = _s.due;
      final next = _s.hasTime && old != null
          ? DateTime(day.year, day.month, day.day, old.hour, old.minute)
          : DateTime(day.year, day.month, day.day);
      final end = _s.end;
      _s = _s.copyWith(due: () => next, end: () => end == null || old == null ? end : end.add(next.difference(old)));
    });
  }

  void _setTime(TimeOfDay? t) {
    setState(() {
      final d = _s.due ?? _today;
      if (t == null) {
        final day = DateTime(d.year, d.month, d.day);
        final end = _s.end;
        _s = _s.copyWith(
          due: () => day,
          hasTime: false,
          end: () => end == null ? null : DateTime(end.year, end.month, end.day),
          reminders: const [],
        );
        return;
      }
      final next = DateTime(d.year, d.month, d.day, t.hour, t.minute);
      final old = _s.due;
      final end = _s.end;
      _s = _s.copyWith(
        due: () => next,
        hasTime: true,
        end: () {
          if (end == null) return null;
          if (!_s.hasTime || old == null) return next.add(const Duration(hours: 1));
          return end.add(next.difference(old));
        },
        reminders: _s.hasTime ? _s.reminders : (_s.reminders.isEmpty ? const [0] : _s.reminders),
      );
    });
  }

  Future<void> _otherTime() async {
    final d = _s.due;
    final t = await showTimePicker(
      context: context,
      initialTime: d != null && _s.hasTime ? TimeOfDay.fromDateTime(d) : const TimeOfDay(hour: 9, minute: 0),
    );
    if (t != null) _setTime(t);
  }

  void _setDuration(Duration? length) {
    final d = _s.due;
    if (d == null) return;
    setState(() => _s = _s.copyWith(end: () => length == null ? null : d.add(length)));
  }

  Future<void> _pickEnd() async {
    final d = _s.due;
    if (d == null) return;
    final day = await showDatePicker(
      context: context,
      initialDate: _s.end ?? d,
      firstDate: DateTime(d.year, d.month, d.day),
      lastDate: DateTime(d.year + 5),
    );
    if (day == null || !mounted) return;
    var end = DateTime(day.year, day.month, day.day);
    if (_s.hasTime) {
      final base = _s.end ?? d.add(const Duration(hours: 1));
      final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
      if (!mounted) return;
      end = DateTime(
        day.year,
        day.month,
        day.day,
        (t ?? TimeOfDay.fromDateTime(base)).hour,
        (t ?? TimeOfDay.fromDateTime(base)).minute,
      );
      if (!end.isAfter(d)) end = d.add(const Duration(hours: 1));
    }
    setState(() => _s = _s.copyWith(end: () => end));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final loc = MaterialLocalizations.of(context);
    final today = _today;
    final due = _s.due;
    final dueDay = due == null ? null : DateTime(due.year, due.month, due.day);
    final saturday = today.add(Duration(days: (DateTime.saturday - today.weekday) % 7));
    final monday = today.add(Duration(days: 8 - today.weekday));
    final quick = <(String, IconData, DateTime?)>[
      (context.tr('today'), AppIcons.today, today),
      (context.tr('tomorrow'), Icons.wb_twilight_rounded, today.add(const Duration(days: 1))),
      (context.tr('thisWeekend'), Icons.weekend_outlined, saturday),
      (context.tr('nextWeek'), Icons.next_week_outlined, monday),
      (context.tr('noDueDate'), Icons.event_busy_outlined, null),
    ];
    const times = [
      TimeOfDay(hour: 9, minute: 0),
      TimeOfDay(hour: 12, minute: 0),
      TimeOfDay(hour: 17, minute: 0),
      TimeOfDay(hour: 20, minute: 0),
    ];
    final currentTime = due != null && _s.hasTime ? TimeOfDay.fromDateTime(due) : null;
    final lengths = _s.hasTime
        ? const [Duration(minutes: 30), Duration(hours: 1), Duration(hours: 2), Duration(hours: 3)]
        : const [Duration(days: 1), Duration(days: 2), Duration(days: 6)];
    final length = due == null || _s.end == null ? null : _s.end!.difference(due);

    Widget label(String text, IconData icon) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Text(text, style: tt.titleSmall),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.tr('schedule'), style: tt.titleLarge),
          const SizedBox(height: 4),
          Text(_s.label(context), style: tt.bodyMedium?.copyWith(color: cs.primary)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (text, icon, day) in quick)
                ChoiceChip(
                  showCheckmark: false,
                  avatar: Icon(icon, size: 18),
                  label: Text(text),
                  selected: day == null ? due == null : dueDay == day,
                  onSelected: (_) => _setDate(day),
                ),
            ],
          ),
          CalendarDatePicker(
            key: ValueKey(dueDay),
            initialDate: dueDay ?? today,
            firstDate: DateTime(today.year - 1),
            lastDate: DateTime(today.year + 5),
            onDateChanged: _setDate,
          ),
          if (due != null) ...[
            label(context.tr('time'), AppIcons.time),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(context.tr('allDay')),
                  selected: !_s.hasTime,
                  onSelected: (_) => _setTime(null),
                ),
                for (final t in times)
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(loc.formatTimeOfDay(t, alwaysUse24HourFormat: true)),
                    selected: currentTime == t,
                    onSelected: (_) => _setTime(t),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.more_time_rounded, size: 18),
                  label: Text(
                    currentTime != null && !times.contains(currentTime)
                        ? loc.formatTimeOfDay(currentTime, alwaysUse24HourFormat: true)
                        : context.tr('otherTime'),
                  ),
                  onPressed: _otherTime,
                ),
              ],
            ),
            label(context.tr(_s.hasTime ? 'duration' : 'lastsDays'), AppIcons.duration),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(context.tr('noEnd')),
                  selected: _s.end == null,
                  onSelected: (_) => _setDuration(null),
                ),
                for (final l in lengths)
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(_lengthLabel(context, l, _s.hasTime)),
                    selected: length == l,
                    onSelected: (_) => _setDuration(l),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.edit_calendar_outlined, size: 18),
                  label: Text(
                    _s.end != null && !lengths.contains(length)
                        ? Schedule._endLabel(context, due, _s.end!, _s.hasTime)
                        : context.tr('pickEnd'),
                  ),
                  onPressed: _pickEnd,
                ),
              ],
            ),
            label(context.tr('repeat'), AppIcons.repeat),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in Recurrence.values)
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(switch (r) {
                      Recurrence.days => context.tr('repeatChooseDays'),
                      Recurrence.interval => context.tr('repeatInterval'),
                      _ => recurrenceLabel(context, r),
                    }),
                    selected: _s.recurrence == r,
                    onSelected: (_) => setState(() {
                      _s = _s.copyWith(
                        recurrence: r,
                        repeatDays: r == Recurrence.days && _s.repeatDays.isEmpty ? [due.weekday] : null,
                      );
                    }),
                  ),
              ],
            ),
            if (_s.recurrence == Recurrence.days) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      showCheckmark: false,
                      label: Text(context.tr(weekdayKeys[d - 1])),
                      selected: _s.repeatDays.contains(d),
                      onSelected: (sel) {
                        final next = {..._s.repeatDays};
                        sel ? next.add(d) : next.remove(d);
                        if (next.isNotEmpty) setState(() => _s = _s.copyWith(repeatDays: next.toList()..sort()));
                      },
                    ),
                ],
              ),
            ],
            if (_s.recurrence == Recurrence.interval)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(context.tr('repeatDaysCount'))),
                    IconButton.filledTonal(
                      onPressed: _s.every > 2 ? () => setState(() => _s = _s.copyWith(every: _s.every - 1)) : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text('${_s.every}', textAlign: TextAlign.center, style: tt.titleLarge),
                    ),
                    IconButton.filledTonal(
                      onPressed: _s.every < 60 ? () => setState(() => _s = _s.copyWith(every: _s.every + 1)) : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
            label(context.tr('reminders'), AppIcons.reminder),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in reminderChoices)
                  FilterChip(
                    showCheckmark: false,
                    label: Text(reminderLabel(context, r)),
                    selected: _s.reminders.contains(r),
                    onSelected: (sel) {
                      final next = {..._s.reminders};
                      sel ? next.add(r) : next.remove(r);
                      if (next.length > TaskItem.maxReminders) return;
                      setState(() => _s = _s.copyWith(reminders: next.toList()..sort()));
                    },
                  ),
              ],
            ),
            if (_s.reminders.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(context.tr('noReminders'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              TextButton(onPressed: () => Navigator.pop(context, widget.initial), child: Text(context.tr('cancel'))),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, _s),
                icon: const Icon(Icons.check_rounded),
                label: Text(context.tr('done')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _lengthLabel(BuildContext context, Duration d, bool hasTime) {
    if (hasTime) return estimateLabel(context, d.inMinutes);
    return context.tr('nDays', {'n': '${d.inDays + 1}'});
  }
}

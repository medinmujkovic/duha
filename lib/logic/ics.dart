import '../models/task.dart';

/// Izvoz zadataka u iCalendar (.ics) format, koji otvaraju Google
/// kalendar, Apple kalendar, Outlook i drugi. Radi bez servera.
class Ics {
  Ics._();

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _date(DateTime d) => '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';

  static String _utc(DateTime d) {
    final u = d.toUtc();
    return '${_date(u)}T${_two(u.hour)}${_two(u.minute)}${_two(u.second)}Z';
  }

  /// Posebni znakovi u tekstu po RFC 5545.
  static String escape(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\r\n', '\\n')
      .replaceAll('\n', '\\n');

  /// Duge linije se prelamaju na 75 bajtova, nastavak počinje razmakom.
  static String fold(String line) {
    final out = StringBuffer();
    var count = 0;
    for (final rune in line.runes) {
      final ch = String.fromCharCode(rune);
      final bytes = rune < 0x80 ? 1 : (rune < 0x800 ? 2 : (rune < 0x10000 ? 3 : 4));
      if (count + bytes > 75) {
        out.write('\r\n ');
        count = 1;
      }
      out.write(ch);
      count += bytes;
    }
    return out.toString();
  }

  static const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  static String? rrule(TaskItem t) => switch (t.recurrence) {
    Recurrence.none => null,
    Recurrence.daily => 'FREQ=DAILY',
    Recurrence.weekdays => 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR',
    Recurrence.weekly => 'FREQ=WEEKLY',
    Recurrence.monthly => 'FREQ=MONTHLY',
    Recurrence.interval => 'FREQ=DAILY;INTERVAL=${t.repeatEvery < 2 ? 2 : t.repeatEvery}',
    Recurrence.days =>
      t.repeatDays.isEmpty
          ? 'FREQ=WEEKLY'
          : 'FREQ=WEEKLY;BYDAY=${t.repeatDays.map((d) => _days[(d - 1) % 7]).join(',')}',
  };

  /// Kalendar od zadataka koji imaju rok. [projectNames] dodaje naziv
  /// projekta u opis.
  static String build(Iterable<TaskItem> tasks, {DateTime? now, Map<String, String> projectNames = const {}}) {
    final stamp = _utc(now ?? DateTime.now());
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Duha//Duha zadaci//BS',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'X-WR-CALNAME:Duha',
    ];
    for (final t in tasks) {
      final due = t.dueDate;
      if (due == null) continue;
      lines
        ..add('BEGIN:VEVENT')
        ..add('UID:${t.projectId}-${t.id}@duha.app')
        ..add('DTSTAMP:$stamp');
      if (t.hasDueTime) {
        final end = t.endDate != null && t.endDate!.isAfter(due)
            ? t.endDate!
            : due.add(Duration(minutes: t.estimateMinutes > 0 ? t.estimateMinutes : 30));
        lines
          ..add('DTSTART:${_utc(due)}')
          ..add('DTEND:${_utc(end)}');
      } else {
        final start = DateTime(due.year, due.month, due.day);
        final e = t.endDate;
        // Kraj cjelodnevnog termina je dan poslije zadnjeg dana.
        final last = e == null ? start : DateTime(e.year, e.month, e.day);
        final end = DateTime(last.year, last.month, last.day + 1);
        lines
          ..add('DTSTART;VALUE=DATE:${_date(start)}')
          ..add('DTEND;VALUE=DATE:${_date(end)}');
      }
      lines.add('SUMMARY:${escape(t.title)}');
      final project = projectNames[t.projectId];
      final desc = [
        if (project != null && project.isNotEmpty) project,
        if (t.description.trim().isNotEmpty) t.description.trim(),
      ].join('\n\n');
      if (desc.isNotEmpty) lines.add('DESCRIPTION:${escape(desc)}');
      if (t.tags.isNotEmpty) lines.add('CATEGORIES:${t.tags.map(escape).join(',')}');
      lines.add(
        'PRIORITY:${switch (t.priority) {
          3 => 1,
          2 => 3,
          1 => 5,
          _ => 9,
        }}',
      );
      if (t.isDone) lines.add('STATUS:CANCELLED');
      final rule = rrule(t);
      if (rule != null) lines.add('RRULE:$rule');
      if (t.hasDueTime) {
        for (final r in t.reminders) {
          lines
            ..add('BEGIN:VALARM')
            ..add('ACTION:DISPLAY')
            ..add('DESCRIPTION:${escape(t.title)}')
            ..add(r == 0 ? 'TRIGGER:PT0M' : 'TRIGGER:-PT${r}M')
            ..add('END:VALARM');
        }
      }
      lines.add('END:VEVENT');
    }
    lines.add('END:VCALENDAR');
    return '${lines.map(fold).join('\r\n')}\r\n';
  }
}

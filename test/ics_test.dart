import 'package:duha_app/logic/ics.dart';
import 'package:duha_app/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 31, 12);

  test('zadatak s vremenom, krajem, ponavljanjem i podsjetnikom', () {
    final t = TaskItem(
      id: 't1',
      projectId: 'p',
      title: 'Sastanak, tim; plan',
      createdBy: 'a',
      dueDate: DateTime.utc(2027, 1, 4, 9),
      hasDueTime: true,
      endDate: DateTime.utc(2027, 1, 4, 10, 30),
      recurrence: Recurrence.days,
      repeatDays: const [1, 3],
      reminders: const [15],
    );
    final ics = Ics.build([t], now: now, projectNames: {'p': 'Posao'});
    expect(ics, contains('DTSTART:20270104T090000Z\r\n'));
    expect(ics, contains('DTEND:20270104T103000Z\r\n'));
    expect(ics, contains('SUMMARY:Sastanak\\, tim\\; plan\r\n'));
    expect(ics, contains('RRULE:FREQ=WEEKLY;BYDAY=MO,WE\r\n'));
    expect(ics, contains('TRIGGER:-PT15M'));
    expect(ics, contains('DESCRIPTION:Posao'));
    expect(ics.startsWith('BEGIN:VCALENDAR\r\n'), isTrue);
    expect(ics.trimRight().endsWith('END:VCALENDAR'), isTrue);
  });

  test('cjelodnevni višednevni termin završava dan poslije', () {
    final t = TaskItem(
      id: 't2',
      projectId: 'p',
      title: 'Godišnji odmor',
      createdBy: 'a',
      dueDate: DateTime(2027, 7, 1),
      endDate: DateTime(2027, 7, 14),
    );
    final ics = Ics.build([t], now: now);
    expect(ics, contains('DTSTART;VALUE=DATE:20270701'));
    expect(ics, contains('DTEND;VALUE=DATE:20270715'));
  });

  test('zadaci bez roka se ne izvoze, duge linije se prelamaju', () {
    final long = 'Č' * 80;
    final ics = Ics.build([
      const TaskItem(id: 'x', projectId: 'p', title: 'Bez roka', createdBy: 'a'),
      TaskItem(id: 'y', projectId: 'p', title: long, createdBy: 'a', dueDate: DateTime(2027, 1, 1)),
    ], now: now);
    expect(ics, isNot(contains('Bez roka')));
    for (final line in ics.split('\r\n')) {
      expect(line.codeUnits.length <= 75 || line.runes.length < 75, isTrue);
    }
    expect(ics, contains('\r\n Č'));
  });
}

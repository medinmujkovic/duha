import 'package:duha_app/logic/task_logic.dart';
import 'package:duha_app/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

TaskItem shared(List<String> who, {Recurrence r = Recurrence.none, DateTime? due}) => TaskItem(
      id: 'task1',
      spaceId: 's1',
      title: 'Prezentacija',
      type: TaskType.shared,
      assigneeIds: who,
      parts: {for (final id in who) id: const TaskPart()},
      createdBy: 'a',
      recurrence: r,
      dueDate: due,
    );

void main() {
  final now = DateTime(2026, 12, 10, 12);

  group('Zajednički zadatak', () {
    test('zatvara se tek kad svi označe svoj dio', () {
      var t = shared(['a', 'b', 'c']);
      t = TaskLogic.applyToggle(t, 'a', true, now);
      expect(t.status, TaskStatus.inProgress);
      expect(TaskLogic.doneParts(t), 1);
      t = TaskLogic.applyToggle(t, 'b', true, now);
      expect(t.isDone, isFalse);
      expect(TaskLogic.progress(t), closeTo(2 / 3, 1e-9));
      t = TaskLogic.applyToggle(t, 'c', true, now);
      expect(t.isDone, isTrue);
      expect(t.completedBy, 'c');
      expect(t.completedAt, now);
    });

    test('poništavanje dijela ponovo otvara zadatak', () {
      var t = shared(['a', 'b']);
      t = TaskLogic.applyToggle(t, 'a', true, now);
      t = TaskLogic.applyToggle(t, 'b', true, now);
      expect(t.isDone, isTrue);
      t = TaskLogic.applyToggle(t, 'b', false, now);
      expect(t.isDone, isFalse);
      expect(t.status, TaskStatus.inProgress);
      expect(t.completedAt, isNull);
      expect(t.parts['a']!.done, isTrue);
    });

    test('član ne može označiti tuđi dio ni zadatak u kojem ne učestvuje', () {
      final t = shared(['a', 'b']);
      expect(TaskLogic.canToggle(t, 'x'), isFalse);
      expect(() => TaskLogic.applyToggle(t, 'x', true, now), throwsStateError);
    });

    test('prepoznaje zadatak koji treba zatvoriti (istovremeni rad bez interneta)', () {
      final t = shared(['a', 'b']).copyWith(parts: {
        'a': const TaskPart(done: true),
        'b': const TaskPart(done: true),
      });
      expect(TaskLogic.needsReconcile(t), isTrue);
      expect(TaskLogic.needsReconcile(t.copyWith(status: TaskStatus.done)), isFalse);
    });
  });

  group('Ostale vrste', () {
    test('lični zadatak se završava i ponovo otvara', () {
      var t = const TaskItem(id: 't', spaceId: 's', title: 'x', createdBy: 'a', assigneeIds: ['a']);
      t = TaskLogic.applyToggle(t, 'a', true, now);
      expect(t.isDone, isTrue);
      t = TaskLogic.applyToggle(t, 'a', false, now);
      expect(t.status, TaskStatus.todo);
      expect(t.completedBy, isNull);
    });

    test('"za bilo koga" može završiti svaki član', () {
      const t = TaskItem(
          id: 't', spaceId: 's', title: 'x', createdBy: 'a', type: TaskType.anyone);
      expect(TaskLogic.applyToggle(t, 'z', true, now).completedBy, 'z');
    });
  });

  group('Ponavljanje', () {
    test('mjesečno pomjera kraj mjeseca na posljednji dan', () {
      expect(TaskLogic.nextDueDate(DateTime(2027, 1, 31), Recurrence.monthly),
          DateTime(2027, 2, 28));
      expect(TaskLogic.nextDueDate(DateTime(2026, 12, 15, 8, 30), Recurrence.monthly),
          DateTime(2027, 1, 15, 8, 30));
    });

    test('sedmično i dnevno', () {
      expect(TaskLogic.nextDueDate(DateTime(2026, 12, 29), Recurrence.weekly),
          DateTime(2027, 1, 5));
      expect(TaskLogic.nextDueDate(DateTime(2026, 12, 31), Recurrence.daily),
          DateTime(2027, 1, 1));
    });

    test('novi primjerak ima predvidiv ID i resetovane dijelove', () {
      var t = shared(['a', 'b'], r: Recurrence.weekly, due: DateTime(2026, 12, 10, 9));
      t = TaskLogic.applyToggle(t, 'a', true, now);
      t = TaskLogic.applyToggle(t, 'b', true, now);
      final next = TaskLogic.nextOccurrence(t, now)!;
      expect(next.id, 'task1_r20261217');
      expect(next.isDone, isFalse);
      expect(next.parts.values.every((p) => !p.done), isTrue);
      expect(next.dueDate, DateTime(2026, 12, 17, 9));
      final after = TaskLogic.nextOccurrence(next.copyWith(status: TaskStatus.done), now)!;
      expect(after.id, 'task1_r20261224');
    });

    test('preskače termine koji su već prošli', () {
      final t = shared(['a'], r: Recurrence.daily, due: DateTime(2026, 11, 1));
      final next = TaskLogic.nextOccurrence(t, now)!;
      expect(TaskLogic.dayOf(next.dueDate!), DateTime(2026, 12, 10));
    });
  });

  group('Prikazi', () {
    test('zajednički zadatak nestaje iz "Danas" kad završim svoj dio', () {
      var t = shared(['a', 'b']);
      expect(TaskLogic.isMine(t, 'a', personalSpace: false), isTrue);
      t = TaskLogic.applyToggle(t, 'a', true, now);
      expect(TaskLogic.isMine(t, 'a', personalSpace: false), isFalse);
      expect(TaskLogic.isMine(t, 'b', personalSpace: false), isTrue);
    });

    test('kašnjenje uzima u obzir vrijeme roka', () {
      final t = const TaskItem(id: 't', spaceId: 's', title: 'x', createdBy: 'a')
          .copyWith(dueDate: DateTime(2026, 12, 10, 11), hasDueTime: true);
      expect(TaskLogic.isOverdue(t, now), isTrue);
      expect(TaskLogic.isOverdue(t.copyWith(hasDueTime: false), now), isFalse);
    });
  });
}

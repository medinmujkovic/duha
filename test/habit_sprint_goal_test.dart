import 'package:duha_app/logic/goal_logic.dart';
import 'package:duha_app/logic/habit_logic.dart';
import 'package:duha_app/logic/sprint_logic.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/project.dart';
import 'package:duha_app/models/sprint.dart';
import 'package:duha_app/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> days(List<DateTime> d) => d.map(HabitLogic.key).toSet();

void main() {
  final now = DateTime(2026, 12, 10, 12); // četvrtak

  group('Navike', () {
    test('niz se ne prekida dok današnji dan nije urađen', () {
      final h = Habit(
        id: 'h',
        projectId: 's',
        name: 'Čitanje',
        log: days([DateTime(2026, 12, 7), DateTime(2026, 12, 8), DateTime(2026, 12, 9)]),
      );
      expect(HabitLogic.currentStreak(h, now), 3);
      final done = h.copyWith(log: {...h.log, HabitLogic.key(now)});
      expect(HabitLogic.currentStreak(done, now), 4);
    });

    test('nezakazani dani ne prekidaju niz', () {
      // Samo ponedjeljak, srijeda, petak
      final h = Habit(
        id: 'h',
        projectId: 's',
        name: 'Trening',
        days: const [1, 3, 5],
        log: days([DateTime(2026, 12, 4), DateTime(2026, 12, 7), DateTime(2026, 12, 9)]),
      );
      expect(HabitLogic.currentStreak(h, now), 3);
    });

    test('propušten dan prekida niz, najduži niz ostaje', () {
      final h = Habit(
        id: 'h',
        projectId: 's',
        name: 'Voda',
        log: days([
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 2),
          DateTime(2026, 12, 3),
          DateTime(2026, 12, 5),
          DateTime(2026, 12, 9),
        ]),
      );
      expect(HabitLogic.currentStreak(h, now), 1);
      expect(HabitLogic.bestStreak(h, now), 3);
    });

    test('uspješnost računa samo zakazane dane od pravljenja navike', () {
      final h = Habit(
        id: 'h',
        projectId: 's',
        name: 'Šetnja',
        createdAt: DateTime(2026, 12, 6),
        log: days([DateTime(2026, 12, 6), DateTime(2026, 12, 8)]),
      );
      // 6., 7., 8., 9. (danas se ne broji jer nije urađeno) = 2/4
      expect(HabitLogic.rate(h, now), 0.5);
    });
  });

  group('Sprint', () {
    final s = Sprint(
      id: 'sp',
      projectId: 's',
      name: 'Sprint 1',
      start: DateTime(2026, 12, 7),
      end: DateTime(2026, 12, 11),
    );
    TaskItem t(String id, {DateTime? doneAt}) => TaskItem(
      id: id,
      projectId: 's',
      title: id,
      createdBy: 'a',
      status: doneAt == null ? TaskStatus.todo : TaskStatus.done,
      completedAt: doneAt,
    );

    test('stvarna linija prati završene zadatke po danima', () {
      final tasks = [
        t('a', doneAt: DateTime(2026, 12, 7, 10)),
        t('b', doneAt: DateTime(2026, 12, 9, 18)),
        t('c'),
        t('d'),
      ];
      final pts = SprintLogic.actual(s, tasks, now);
      expect(pts.map((p) => p.remaining), [3, 3, 2, 2]);
      expect(SprintLogic.daysLeft(s, now), 2);
      expect(SprintLogic.progress(tasks), 0.5);
    });

    test('idealna linija ide od ukupnog do nule', () {
      final pts = SprintLogic.ideal(s, 8);
      expect(pts.first.remaining, 8);
      expect(pts.last.remaining, 0);
      expect(pts.length, 5);
    });
  });

  test('napredak cilja je prosjek koraka, projekata i navika', () {
    final g = Goal(
      id: 'g',
      projectId: 's',
      title: 'Akreditacija',
      projectIds: const ['p1'],
      milestones: const [
        Milestone(text: 'a', done: true),
        Milestone(text: 'b'),
      ],
    );
    final progress = GoalLogic.progress(
      g,
      projects: {
        'p1': const Project(
          id: 'p1',
          name: 'P',
          isInbox: false,
          ownerId: 'a',
          memberIds: ['a'],
          roles: {},
          memberNames: {},
          taskCount: 4,
          doneCount: 3,
        ),
      },
      habits: const {},
      now: now,
    );
    expect(progress, closeTo((0.5 + 0.75) / 2, 1e-9));
  });
}

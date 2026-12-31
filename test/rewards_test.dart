import 'package:duha_app/logic/rewards.dart';
import 'package:duha_app/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nivoi rastu sve sporije', () {
    expect(Rewards.levelOf(0), 1);
    expect(Rewards.levelOf(99), 1);
    expect(Rewards.levelOf(100), 2);
    expect(Rewards.levelOf(300), 3);
    expect(Rewards.pointsForLevel(4), 600);
    expect(Rewards.levelProgress(200), closeTo(0.5, 0.001));
  });

  test('bodovi prema prioritetu, podzadatak pola', () {
    const t = TaskItem(id: 't', projectId: 'p', title: 'x', createdBy: 'a', priority: 3);
    expect(Rewards.pointsFor(t), 25);
    expect(Rewards.pointsFor(t.copyWith(parentId: 'p1')), 13);
    expect(Rewards.pointsFor(t.copyWith(priority: 0)), 10);
  });

  test('niz dnevnog cilja: danas se broji tek kad je cilj ispunjen', () {
    final now = DateTime(2026, 12, 31, 15);
    final days = {'20261228': 5, '20261229': 6, '20261230': 5, '20261231': 2};
    expect(Rewards.goalStreak(days, 5, now), 3);
    expect(Rewards.goalStreak({...days, '20261231': 5}, 5, now), 4);
    expect(Rewards.goalStreak({'20261229': 5}, 5, now), 0);
    expect(Rewards.bestGoalStreak({...days, '20261201': 9, '20261202': 9}, 5), 3);
  });

  test('brojači s profila i dostignuća', () {
    final s = Score.fromProfile({
      'score': {
        'points': 120,
        'done': 12,
        'early': 1,
        'focus': 30,
        'days': {'20261231': 3, '20261230': 0},
      },
    });
    expect(s.level, 2);
    expect(s.days.keys, ['20261231']);
    final list = Rewards.achievements(s, goal: 3, bestHabitStreak: 8, sharedProjects: 0);
    final unlocked = {for (final a in list.where((a) => a.unlocked)) a.key};
    expect(unlocked, containsAll(['achFirst', 'achTen', 'achHabit7']));
    expect(unlocked.contains('achHundred'), isFalse);
    expect(Score.fromProfile(const {}).points, 0);
  });
}

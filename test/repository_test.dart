import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/space.dart';
import 'package:duha_app/models/sprint.dart';
import 'package:duha_app/models/task.dart';
import 'package:duha_app/services/repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  late FakeFirebaseFirestore db;
  late Repository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = Repository(db);
  });

  Future<Project> project(String spaceId, String id) async {
    final d = await db.collection('spaces').doc(spaceId).collection('projects').doc(id).get();
    return Project.fromDoc(spaceId, d);
  }

  test('prva prijava pravi lični prostor', () async {
    await repo.ensureUser(uid: 'a', email: 'a@x.ba', name: 'Amra', personalName: 'Moj prostor');
    final spaces = await repo.streamMySpaces('a').first;
    expect(spaces.single.isPersonal, isTrue);
    expect(spaces.single.nameOf('a'), 'Amra');
  });

  test('grupa, kod za pozivnicu i pridruživanje', () async {
    final id = await repo.createGroup('Laboratorij', 'a', 'Amra');
    final code = (await db.collection('spaces').doc(id).get()).data()!['inviteCode'] as String;
    final name = await repo.joinByCode(code.toLowerCase(), 'b', 'Belma');
    expect(name, 'Laboratorij');
    final s = (await repo.streamSpace(id).first)!;
    expect(s.memberIds, ['a', 'b']);
    expect(s.roleOf('b'), MemberRole.member);
    expect(() => repo.joinByCode('NEPOSTOJI', 'c', 'C'), throwsA(isA<JoinException>()));
  });

  test('zajednički zadatak u projektu: dijelovi, zatvaranje, brojači, ponavljanje', () async {
    final sid = await repo.createGroup('Tim', 'a', 'Amra');
    final pid = await repo.addProject(sid, 'Audit', 'a');
    final id = repo.createTask(
      TaskItem(
        id: '', spaceId: sid, projectId: pid, title: 'Priprema', createdBy: 'a',
        type: TaskType.shared, assigneeIds: const ['a', 'b'],
        parts: const {'a': TaskPart(), 'b': TaskPart()},
        dueDate: DateTime(2026, 12, 10, 9), recurrence: Recurrence.weekly,
      ),
      'Amra',
    );
    await settle();
    expect((await project(sid, pid)).taskCount, 1);

    var t = (await repo.streamTask(sid, id).first)!;
    t = repo.toggle(t, 'a', 'Amra', true);
    await settle();
    t = (await repo.streamTask(sid, id).first)!;
    expect(t.isDone, isFalse);
    expect(t.parts['a']!.done, isTrue);

    repo.toggle(t, 'b', 'Belma', true);
    await settle();
    t = (await repo.streamTask(sid, id).first)!;
    expect(t.isDone, isTrue);
    expect(t.completedBy, 'b');

    final p = await project(sid, pid);
    expect(p.doneCount, 1);
    expect(p.taskCount, 2, reason: 'sljedeći sedmični primjerak je dodan u projekat');
    final open = await repo.streamOpenTasks(sid).first;
    expect(open.single.title, 'Priprema');
    expect(open.single.parts.values.every((x) => !x.done), isTrue);

    final acts = await repo.streamActivity(sid).first;
    expect(acts.map((a) => a.action), containsAll(['task_created', 'part_done', 'task_auto_done']));
  });

  test('istovremeno završeni dijelovi se zatvaraju tačno jednom', () async {
    final sid = await repo.createGroup('Tim', 'a', 'Amra');
    await db.collection('spaces').doc(sid).collection('tasks').doc('t1').set({
      'title': 'X', 'type': 'shared', 'status': 'inProgress', 'assigneeIds': ['a', 'b'],
      'parts': {'a': {'done': true}, 'b': {'done': true}}, 'createdBy': 'a', 'completedAt': null,
    });
    final t = (await repo.streamTask(sid, 't1').first)!;
    await repo.reconcile(t, 'a', 'Amra');
    await repo.reconcile(t, 'b', 'Belma');
    final done = (await repo.streamTask(sid, 't1').first)!;
    expect(done.isDone, isTrue);
    final acts = await repo.streamActivity(sid).first;
    expect(acts.where((a) => a.action == 'task_auto_done').length, 1);
  });

  test('brisanje i premještanje zadatka ažurira brojače projekata', () async {
    final sid = await repo.createGroup('Tim', 'a', 'Amra');
    final p1 = await repo.addProject(sid, 'P1', 'a');
    final p2 = await repo.addProject(sid, 'P2', 'a');
    final id = repo.createTask(TaskItem(id: '', spaceId: sid, projectId: p1, title: 'T', createdBy: 'a'), 'Amra');
    await settle();
    final t = (await repo.streamTask(sid, id).first)!;
    await repo.updateTask(t, t.copyWith(projectId: p2));
    expect((await project(sid, p1)).taskCount, 0);
    expect((await project(sid, p2)).taskCount, 1);
    await repo.deleteTask(t.copyWith(projectId: p2));
    expect((await project(sid, p2)).taskCount, 0);
  });

  test('navika: označavanje dana', () async {
    await repo.saveHabit(const Habit(id: '', spaceId: 'p_a', name: 'Čitanje'));
    var h = (await repo.streamHabits('p_a').first).single;
    await repo.setHabitDone(h, DateTime(2026, 12, 10), true);
    h = (await repo.streamHabits('p_a').first).single;
    expect(h.log, {'20261210'});
    await repo.setHabitDone(h, DateTime(2026, 12, 10), false);
    h = (await repo.streamHabits('p_a').first).single;
    expect(h.log, isEmpty);
  });

  test('zatvaranje sprinta prebacuje nedovršene zadatke u sljedeći', () async {
    final sid = await repo.createGroup('Tim', 'a', 'Amra');
    final s1 = await repo.saveSprint(Sprint(id: '', spaceId: sid, name: 'S1',
        start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 14), status: SprintStatus.active));
    final s2 = await repo.saveSprint(Sprint(id: '', spaceId: sid, name: 'S2',
        start: DateTime(2026, 12, 15), end: DateTime(2026, 12, 28)));
    final a = repo.createTask(TaskItem(id: '', spaceId: sid, title: 'A', createdBy: 'a'), 'Amra');
    final b = repo.createTask(TaskItem(id: '', spaceId: sid, title: 'B', createdBy: 'a'), 'Amra');
    await settle();
    await repo.setSprint(sid, [a, b], s1);
    var tasks = await repo.streamSprintTasks(sid, s1).first;
    expect(tasks.length, 2);
    repo.toggle(tasks.firstWhere((t) => t.id == a), 'a', 'Amra', true);
    await settle();
    tasks = await repo.streamSprintTasks(sid, s1).first;
    final sprint = (await repo.streamSprints(sid).first).firstWhere((s) => s.id == s1);
    await repo.closeSprint(sprint, tasks.where((t) => !t.isDone).toList(), moveTo: s2);
    expect((await repo.streamSprintTasks(sid, s2).first).single.id, b);
    expect((await repo.streamSprints(sid).first).firstWhere((s) => s.id == s1).status,
        SprintStatus.done);
  });

  test('poruka sa spominjanjem bilježi aktivnost za spomenutog člana', () async {
    final sid = await repo.createGroup('Tim', 'a', 'Amra');
    await repo.sendMessage(sid, 'a', 'Amra', 'Pogledaj @belma', mentions: const ['b']);
    final msgs = await repo.streamMessages(sid).first;
    expect(msgs.single.text, 'Pogledaj @belma');
    final acts = await repo.streamActivity(sid).first;
    expect(acts.single.targetIds, ['b']);
  });
}

import 'package:duha_app/logic/rewards.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/project.dart';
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

  Future<Project> project(String id) async => Project.fromDoc(await db.collection('spaces').doc(id).get());
  Future<TaskItem> task(String pid, String id) async => (await repo.getTask(pid, id))!;
  Future<String> newProject([String name = 'Tim']) =>
      repo.createProject(name: name, uid: 'a', memberName: 'Amra', emoji: '🧪');

  test('prva prijava pravi Inbox', () async {
    await repo.ensureUser(uid: 'a', email: 'a@x.ba', name: 'Amra', inboxName: 'Inbox');
    final projects = await repo.streamMyProjects('a').first;
    expect(projects.single.isInbox, isTrue);
    expect(projects.single.hasSections, isTrue);
    expect(projects.single.nameOf('a'), 'Amra');
  });

  test('projekat s kodom za pozivnicu i pridruživanje', () async {
    final id = await newProject('Laboratorij');
    final p = await project(id);
    expect(p.isShared, isFalse);
    expect(p.emoji, '🧪');
    final name = await repo.joinByCode(p.inviteCode!.toLowerCase(), 'b', 'Belma');
    expect(name, 'Laboratorij');
    final after = await project(id);
    expect(after.memberIds, ['a', 'b']);
    expect(after.isShared, isTrue);
    expect(after.roleOf('b'), MemberRole.member);
    expect(() => repo.joinByCode('NEPOSTOJI', 'c', 'C'), throwsA(isA<JoinException>()));
  });

  test('zajednički zadatak: dijelovi, zatvaranje, brojači, ponavljanje', () async {
    final pid = await newProject();
    final id = repo.createTask(
      TaskItem(
        id: '',
        projectId: pid,
        title: 'Priprema',
        createdBy: 'a',
        type: TaskType.shared,
        assigneeIds: const ['a', 'b'],
        parts: const {'a': TaskPart(), 'b': TaskPart()},
        dueDate: DateTime(2026, 12, 10, 9),
        recurrence: Recurrence.weekly,
        description: 'Plan\n[x] stavka',
      ),
      'Amra',
    );
    await settle();
    expect((await project(pid)).taskCount, 1);

    var t = repo.toggle(await task(pid, id), 'a', 'Amra', true);
    await settle();
    t = await task(pid, id);
    expect(t.isDone, isFalse);
    expect(t.parts['a']!.done, isTrue);

    repo.toggle(t, 'b', 'Belma', true);
    await settle();
    t = await task(pid, id);
    expect(t.isDone, isTrue);
    expect(t.completedBy, 'b');

    final p = await project(pid);
    expect(p.doneCount, 1);
    expect(p.taskCount, 2, reason: 'sljedeći sedmični primjerak je dodan u projekat');
    final open = await repo.streamOpenTasks(pid).first;
    expect(open.single.title, 'Priprema');
    expect(open.single.parts.values.every((x) => !x.done), isTrue);
    expect(open.single.description, 'Plan\n[ ] stavka', reason: 'stavke se poništavaju u novom primjerku');

    final acts = await repo.streamActivity(pid).first;
    expect(acts.map((a) => a.action), containsAll(['task_created', 'part_done', 'task_auto_done']));
  });

  test('istovremeno završeni dijelovi se zatvaraju tačno jednom', () async {
    final pid = await newProject();
    await db.collection('spaces').doc(pid).collection('tasks').doc('t1').set({
      'title': 'X',
      'type': 'shared',
      'status': 'inProgress',
      'assigneeIds': ['a', 'b'],
      'parts': {
        'a': {'done': true},
        'b': {'done': true},
      },
      'createdBy': 'a',
      'completedAt': null,
    });
    final t = await task(pid, 't1');
    await repo.reconcile(t, 'a', 'Amra');
    await repo.reconcile(t, 'b', 'Belma');
    expect((await task(pid, 't1')).isDone, isTrue);
    final acts = await repo.streamActivity(pid).first;
    expect(acts.where((a) => a.action == 'task_auto_done').length, 1);
  });

  test('podzadaci: brojači na roditelju, završetak roditelja završava potomke', () async {
    final pid = await newProject();
    final parent = repo.createTask(TaskItem(id: '', projectId: pid, title: 'Selidba', createdBy: 'a'), 'Amra');
    final c1 = repo.createTask(
      TaskItem(id: '', projectId: pid, parentId: parent, title: 'Kuhinja', createdBy: 'a'),
      'Amra',
    );
    final c2 = repo.createTask(
      TaskItem(id: '', projectId: pid, parentId: parent, title: 'Soba', createdBy: 'a'),
      'Amra',
    );
    final g1 = repo.createTask(TaskItem(id: '', projectId: pid, parentId: c1, title: 'Posuđe', createdBy: 'a'), 'Amra');
    await settle();
    var p = await task(pid, parent);
    expect((p.subCount, p.subDone), (2, 0));
    expect((await task(pid, c1)).subCount, 1);

    repo.toggle(await task(pid, c2), 'a', 'Amra', true);
    await settle();
    p = await task(pid, parent);
    expect(p.subDone, 1);

    repo.toggle(p, 'a', 'Amra', true, openDescendants: [await task(pid, c1), await task(pid, g1)]);
    await settle();
    expect((await task(pid, c1)).isDone, isTrue);
    expect((await task(pid, g1)).isDone, isTrue);
    expect((await task(pid, parent)).subDone, 2);
    expect((await project(pid)).doneCount, 4);
    expect(await repo.streamOpenTasks(pid).first, isEmpty);

    final kids = await repo.streamChildren(pid, parent).first;
    expect(kids.map((k) => k.title), unorderedEquals(['Kuhinja', 'Soba']));
  });

  test('brisanje zadatka s podzadacima ažurira brojače', () async {
    final pid = await newProject();
    final parent = repo.createTask(TaskItem(id: '', projectId: pid, title: 'P', createdBy: 'a'), 'Amra');
    final child = repo.createTask(
      TaskItem(id: '', projectId: pid, parentId: parent, title: 'C', createdBy: 'a'),
      'Amra',
    );
    await settle();
    await repo.deleteTask(await task(pid, parent), descendants: [await task(pid, child)]);
    expect((await project(pid)).taskCount, 0);
    expect(await repo.getTask(pid, child), isNull);
  });

  test('premještanje zadatka (s podzadatkom i komentarom) u drugi projekat', () async {
    final from = await newProject('A');
    final to = await newProject('B');
    final t = repo.createTask(TaskItem(id: '', projectId: from, title: 'T', createdBy: 'a'), 'Amra');
    final c = repo.createTask(TaskItem(id: '', projectId: from, parentId: t, title: 'C', createdBy: 'a'), 'Amra');
    await settle();
    await repo.addComment(await task(from, t), 'a', 'Amra', 'Bilješka');
    await repo.moveTask(await task(from, t), to, descendants: [await task(from, c)]);
    expect(await repo.getTask(from, t), isNull);
    final moved = await task(to, t);
    expect(moved.commentCount, 1);
    expect((await task(to, c)).parentId, t);
    expect((await repo.streamComments(to, t).first).single.text, 'Bilješka');
    expect((await project(from)).taskCount, 0);
    expect((await project(to)).taskCount, 2);
  });

  test('sekcije: dodavanje, redoslijed, brisanje vraća zadatke bez sekcije', () async {
    final pid = await newProject();
    final s1 = await repo.addSection(await project(pid), 'Priprema');
    final s2 = await repo.addSection(await project(pid), 'Izvedba');
    await repo.moveSection(await project(pid), s2, -1);
    expect((await project(pid)).sections.map((s) => s.name), ['Izvedba', 'Priprema']);
    final t = repo.createTask(TaskItem(id: '', projectId: pid, sectionId: s1, title: 'T', createdBy: 'a'), 'Amra');
    await settle();
    await repo.deleteSection(await project(pid), s1, [await task(pid, t)]);
    expect((await task(pid, t)).sectionId, isNull);
    expect((await project(pid)).sections.single.id, s2);
  });

  test('projekat iz ranije verzije: projekti grupe postaju sekcije', () async {
    await db.collection('spaces').doc('g1').set({
      'name': 'Stara grupa',
      'type': 'group',
      'ownerId': 'a',
      'memberIds': ['a'],
      'roles': {'a': 'owner'},
      'memberNames': {'a': 'Amra'},
    });
    await db.collection('spaces').doc('g1').collection('projects').doc('old').set({'name': 'Audit'});
    await db.collection('spaces').doc('g1').collection('tasks').doc('t').set({
      'title': 'Stari',
      'projectId': 'old',
      'status': 'todo',
      'createdBy': 'a',
      'completedAt': null,
      'checklist': [
        {'text': 'Jedan', 'done': true},
      ],
    });
    final legacy = await project('g1');
    expect(legacy.hasSections, isFalse);
    var t = await task('g1', 't');
    expect(t.sectionId, 'old');
    expect(t.description, '[x] Jedan', reason: 'kontrolna lista je prebačena u opis');

    await repo.upgradeLegacyProject(legacy);
    final p = await project('g1');
    expect(p.sections.single.name, 'Audit');
    expect(p.taskCount, 1);
    expect(p.sectionById(t.sectionId)?.name, 'Audit');

    await repo.updateTask(t, t.copyWith(title: 'Novi'));
    final raw = (await db.collection('spaces').doc('g1').collection('tasks').doc('t').get()).data()!;
    expect(raw.containsKey('checklist'), isFalse);
    expect(raw.containsKey('projectId'), isFalse);
    t = await task('g1', 't');
    expect(t.sectionId, 'old');
    expect(t.description, '[x] Jedan');
  });

  test('pomjeranje zakašnjelih na danas čuva vrijeme i trajanje', () async {
    final pid = await newProject();
    final id = repo.createTask(
      TaskItem(
        id: '',
        projectId: pid,
        title: 'Sastanak',
        createdBy: 'a',
        dueDate: DateTime(2026, 12, 1, 10),
        hasDueTime: true,
        endDate: DateTime(2026, 12, 1, 11, 30),
      ),
      'Amra',
    );
    await settle();
    await repo.reschedule([await task(pid, id)], DateTime(2026, 12, 31));
    final t = await task(pid, id);
    expect(t.dueDate, DateTime(2026, 12, 31, 10));
    expect(t.endDate, DateTime(2026, 12, 31, 11, 30));
  });

  test('vlastito polje i stil oznake', () async {
    final pid = await newProject();
    await repo.setFields(pid, const [CustomField(id: 'f1', name: 'Budžet', type: FieldType.number)]);
    final id = repo.createTask(TaskItem(id: '', projectId: pid, title: 'T', createdBy: 'a'), 'Amra');
    await settle();
    await repo.setCustomValue(await task(pid, id), 'f1', 250);
    expect((await task(pid, id)).custom['f1'], 250);
    expect((await project(pid)).fields.single.type, FieldType.number);

    await repo.setTagStyle('a', 'posao', color: 0xFF3949AB, emoji: '💼');
    final profile = await repo.streamProfile('a').first;
    expect((profile['tagStyles'] as Map)['posao'], {'color': 0xFF3949AB, 'emoji': '💼'});
  });

  test('navika: označavanje dana', () async {
    await repo.saveHabit(const Habit(id: '', projectId: 'p_a', name: 'Čitanje'));
    var h = (await repo.streamHabits('p_a').first).single;
    await repo.setHabitDone(h, DateTime(2026, 12, 10), true);
    h = (await repo.streamHabits('p_a').first).single;
    expect(h.log, {'20261210'});
    await repo.setHabitDone(h, DateTime(2026, 12, 10), false);
    h = (await repo.streamHabits('p_a').first).single;
    expect(h.log, isEmpty);
  });

  test('zatvaranje sprinta prebacuje nedovršene zadatke u sljedeći', () async {
    final pid = await newProject();
    final s1 = await repo.saveSprint(
      Sprint(
        id: '',
        projectId: pid,
        name: 'S1',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 14),
        status: SprintStatus.active,
      ),
    );
    final s2 = await repo.saveSprint(
      Sprint(id: '', projectId: pid, name: 'S2', start: DateTime(2026, 12, 15), end: DateTime(2026, 12, 28)),
    );
    final a = repo.createTask(TaskItem(id: '', projectId: pid, title: 'A', createdBy: 'a'), 'Amra');
    final b = repo.createTask(TaskItem(id: '', projectId: pid, title: 'B', createdBy: 'a'), 'Amra');
    await settle();
    await repo.setSprint(pid, [a, b], s1);
    var tasks = await repo.streamSprintTasks(pid, s1).first;
    expect(tasks.length, 2);
    repo.toggle(tasks.firstWhere((t) => t.id == a), 'a', 'Amra', true);
    await settle();
    tasks = await repo.streamSprintTasks(pid, s1).first;
    final sprint = (await repo.streamSprints(pid).first).firstWhere((s) => s.id == s1);
    await repo.closeSprint(sprint, tasks.where((t) => !t.isDone).toList(), moveTo: s2);
    expect((await repo.streamSprintTasks(pid, s2).first).single.id, b);
    expect((await repo.streamSprints(pid).first).firstWhere((s) => s.id == s1).status, SprintStatus.done);
  });

  test('poruka sa spominjanjem bilježi aktivnost za spomenutog člana', () async {
    final pid = await newProject();
    await repo.sendMessage(pid, 'a', 'Amra', 'Pogledaj @belma', mentions: const ['b']);
    final msgs = await repo.streamMessages(pid).first;
    expect(msgs.single.text, 'Pogledaj @belma');
    final acts = await repo.streamActivity(pid).first;
    expect(acts.single.targetIds, ['b']);
  });

  test('nagrade: bodovi i dani se mijenjaju sa završavanjem i vraćanjem', () async {
    await repo.ensureUser(uid: 'a', email: 'a@x.ba', name: 'Amra', inboxName: 'Inbox');
    final id = repo.createTask(
      const TaskItem(id: '', projectId: 'p_a', title: 'Hitno', createdBy: 'a', priority: 3),
      'Amra',
    );
    await settle();
    final t = await task('p_a', id);
    final done = await repo.toggleNow(t, 'a', 'Amra', true);
    var score = Score.fromProfile((await db.collection('users').doc('a').get()).data()!);
    expect(score.points, 25);
    expect(score.done, 1);
    expect(score.today(DateTime.now()), 1);
    await repo.toggleNow(done, 'a', 'Amra', false);
    score = Score.fromProfile((await db.collection('users').doc('a').get()).data()!);
    expect(score.points, 0);
    expect(score.done, 0);

    await repo.saveHabit(const Habit(id: '', projectId: 'p_a', name: 'Voda'));
    final h = (await repo.streamHabits('p_a').first).single;
    await repo.setHabitDone(h, DateTime.now(), true, uid: 'a');
    score = Score.fromProfile((await db.collection('users').doc('a').get()).data()!);
    expect(score.points, Rewards.habitPoints);
    expect(score.today(DateTime.now()), 1);
  });

  test('komentar: ispravka teksta i oznaka ispravke', () async {
    final pid = await newProject();
    final id = repo.createTask(TaskItem(id: '', projectId: pid, title: 'Plan', createdBy: 'a'), 'Amra');
    await settle();
    final t = await task(pid, id);
    await repo.addComment(t, 'a', 'Amra', 'Prvi tekst');
    var list = await repo.streamComments(pid, id).first;
    await repo.editComment(t, list.single.id, 'Ispravljen tekst');
    list = await repo.streamComments(pid, id).first;
    expect(list.single.text, 'Ispravljen tekst');
    expect(list.single.edited, isTrue);
  });

  test('brisanje naloga: vlastiti projekti i Inbox nestaju, iz tuđih se izlazi', () async {
    await repo.ensureUser(uid: 'a', email: 'a@x.ba', name: 'Amra', inboxName: 'Inbox');
    await repo.ensureUser(uid: 'b', email: 'b@x.ba', name: 'Belma', inboxName: 'Inbox');
    final mine = await newProject('Moj');
    final theirs = await repo.createProject(name: 'Njen', uid: 'b', memberName: 'Belma');
    final code = (await db.collection('spaces').doc(theirs).get()).data()!['inviteCode'] as String;
    await repo.joinByCode(code, 'a', 'Amra');
    final projects = await repo.streamMyProjects('a').first;
    expect(repo.ownedShared('a', projects), isEmpty);
    final exported = await repo.exportMyData('a', projects);
    expect((exported['projects']! as List).length, 3);
    await repo.deleteMyData('a', 'Amra', projects);
    expect((await db.collection('spaces').doc(mine).get()).exists, isFalse);
    expect((await db.collection('spaces').doc('p_a').get()).exists, isFalse);
    expect((await db.collection('users').doc('a').get()).exists, isFalse);
    final other = await project(theirs);
    expect(other.memberIds, ['b']);
  });
}

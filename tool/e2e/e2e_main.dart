// Provjera podatkovnog sloja na Firebase emulatorima (samo za razvoj).
// Pokreće stvarni Repository i AppData protiv stvarnih sigurnosnih pravila.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:duha_app/firebase_options.dart';
import 'package:duha_app/logic/description_logic.dart';
import 'package:duha_app/logic/templates.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/project.dart';
import 'package:duha_app/models/sprint.dart';
import 'package:duha_app/models/task.dart';
import 'package:duha_app/services/app_data.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

void log(String s) => debugPrint('E2E: $s');

final _failures = <String>[];

void check(String what, Object? actual, Object? expected) {
  final ok = actual == expected;
  log('${ok ? 'ok  ' : 'FAIL'} $what: $actual${ok ? '' : ' (očekivano $expected)'}');
  if (!ok) _failures.add(what);
}

Future<void> wait([int s = 2]) => Future<void>.delayed(Duration(seconds: s));

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.web);
    FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8085);
    await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: false);

    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: 'a${DateTime.now().millisecondsSinceEpoch}@test.ba',
      password: 'lozinka123',
    );
    final uid = cred.user!.uid;
    log('user $uid');
    final repo = Repository();
    repo.onWriteError = (e) {
      log('FAIL upis: $e');
      _failures.add('upis');
    };
    // Isti redoslijed kao u aplikaciji: AppData već prati projekte dok se Inbox tek pravi.
    final data = AppData(repo: repo, uid: uid, displayName: 'Ana');
    await repo.ensureUser(uid: uid, email: cred.user!.email, name: 'Ana', inboxName: 'Inbox');
    await wait();
    final inbox = data.inbox;
    log('projects ${data.projects.length} inbox ${inbox?.id} error ${data.error}');
    if (inbox == null) {
      _failures.add('inbox');
      log('RESULT FAIL inbox');
      log('DONE');
      return;
    }

    Future<T?> step<T>(String name, Future<T> Function() f) async {
      try {
        final r = await f();
        log('$name ok');
        return r;
      } catch (e) {
        log('FAIL $name: $e');
        _failures.add(name);
        return null;
      }
    }

    // Lični zadaci, navika, cilj u Inboxu.
    await step(
      'inbox zadatak',
      () async => repo.createTask(
        TaskItem(id: '', projectId: inbox.id, title: 'Zadatak', createdBy: uid, dueDate: DateTime.now()),
        'Ana',
      ),
    );
    await step('navika', () => repo.saveHabit(Habit(id: '', projectId: inbox.id, name: 'Čitanje')));
    await step(
      'cilj',
      () => repo.saveGoal(
        Goal(
          id: '',
          projectId: inbox.id,
          title: 'Cilj',
          createdBy: uid,
          milestones: const [Milestone(text: 'Korak 1')],
        ),
      ),
    );

    // Projekat sa sekcijom, poljem, podzadacima i opisom.
    final pid = await step(
      'novi projekat',
      () => repo.createProject(name: 'Tim', uid: uid, memberName: 'Ana', emoji: '🧪'),
    );
    await wait();
    if (pid == null) throw StateError('nema projekta');
    final sec = await step('sekcija', () => repo.addSection(data.projectById(pid)!, 'Priprema'));
    await step('vlastito polje', () => repo.setFields(pid, const [CustomField(id: 'f', name: 'Faza')]));
    final parent = repo.createTask(
      TaskItem(
        id: '',
        projectId: pid,
        sectionId: sec,
        title: 'Glavni',
        createdBy: uid,
        assigneeIds: [uid],
        description: 'Opis\n[ ] stavka',
      ),
      'Ana',
    );
    await wait();
    await step(
      'podzadatak',
      () async => repo.createTask(
        TaskItem(id: 'child', projectId: pid, parentId: parent, title: 'Pod', createdBy: uid, assigneeIds: [uid]),
        'Ana',
      ),
    );
    await wait();
    check('podzadaci na roditelju', data.tree.byId(pid, parent)?.subCount, 1);
    check('dijete u stablu', data.tree.childrenOf(data.tree.byId(pid, parent)!).length, 1);
    check('brojač projekta', data.projectById(pid)?.taskCount, 2);

    // Šablon, plan dana, fokus, pomjeranje.
    await step(
      'projekat iz šablona',
      () => repo.createProject(
        name: 'Audit',
        uid: uid,
        memberName: 'Ana',
        tasks: [
          for (final t in builtInTemplates.first.tasks)
            TaskItem(id: '', projectId: '', title: t.bs, createdBy: uid, assigneeIds: [uid]),
        ],
      ),
    );
    await step(
      'šablon u profilu',
      () => repo.saveTemplate(uid, 'Moj šablon', [
        {'title': 'A', 'offsetDays': 0, 'priority': 1},
      ]),
    );
    await wait();
    final first = data.tree.byId(pid, parent)!;
    await step('fokus minute', () => repo.addFocus(first, 25));
    await step('plan dana', () => data.setMyDay([first]));
    await step('na danas', () => repo.reschedule([data.openIn(inbox.id).first], DateTime.now()));
    await step('stil oznake', () => repo.setTagStyle(uid, 'posao', color: 0xFF3949AB, emoji: '💼'));
    await wait();
    check('plan dana', data.myDayTasks.length, 1);
    check('moji šabloni', data.templates.length, 1);
    check('fokus zapisan', data.tree.byId(pid, parent)?.focusMinutes, 25);
    check('stil oznake', data.tagStyle('posao')?.emoji, '💼');
    check('projekti', data.projects.length, 3);
    check('otvoreni zadaci', data.allOpenTasks.length, 3 + builtInTemplates.first.tasks.length);
    check('ciljevi', data.allGoals.length, 1);
    check('navike', data.habits.length, 1);
    check('greška', data.error, null);

    // v6: bodovi, komentar s ispravkom, projekat bez čekanja servera.
    final scored = data.openIn(inbox.id).first;
    TaskItem? doneTask;
    await step('završetak s bodovima', () async => doneTask = await repo.toggleNow(scored, uid, 'Ana', true));
    await wait();
    check('bodovi', data.score.points > 0, true);
    check('danas završeno', data.score.today(DateTime.now()), 1);
    await step('vraćanje oduzima bodove', () => repo.toggleNow(doneTask!, uid, 'Ana', false));
    await wait();
    check('bodovi vraćeni', data.score.points, 0);
    await step('komentar', () => repo.addComment(first, uid, 'Ana', 'Prvi'));
    await wait();
    final comments = await repo.streamComments(first.projectId, first.id).first;
    await step('ispravka komentara', () => repo.editComment(first, comments.single.id, 'Ispravljen'));
    final templateId = await data.createProject(
      name: 'Brzi šablon',
      sections: ['Plan'],
      tasks: [
        TaskItem(id: '', projectId: '', sectionId: 'Plan', title: 'Prvi korak', createdBy: uid, assigneeIds: [uid]),
      ],
    );
    check('šablon odmah vidljiv', data.openIn(templateId).length, 1);
    await wait();
    await wait();
    check('šablon potvrđen', data.projectById(templateId)?.synced, true);
    check('šablon zadaci', data.openIn(templateId).length, 1);
    check('greška nakon v6 koraka', data.error, null);

    // Drugi član: pridruživanje i rad u podijeljenom projektu.
    final code = data.projectById(pid)?.inviteCode;
    await FirebaseAuth.instance.signOut();
    data.dispose();
    final c2 = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: 'b${DateTime.now().millisecondsSinceEpoch}@test.ba',
      password: 'lozinka123',
    );
    final uid2 = c2.user!.uid;
    final d2 = AppData(repo: repo, uid: uid2, displayName: 'Bob');
    await repo.ensureUser(uid: uid2, email: c2.user!.email, name: 'Bob', inboxName: 'Inbox');
    await step('pridruživanje', () => repo.joinByCode(code!, uid2, 'Bob'));
    await wait(6);
    check('drugi član: projekti', d2.projects.length, 2);
    check('drugi član: zadaci projekta', d2.openIn(pid).length, 2);
    final p2 = d2.projectById(pid);
    if (p2 != null) {
      await step('član dodaje sekciju', () => repo.addSection(p2, 'Izvedba'));
      final child = d2.tree.byId(pid, 'child');
      final glavni = d2.tree.byId(pid, parent);
      if (child != null && glavni != null) {
        // Bob nije dodijeljen zadacima, a ipak smije premještati i komentarisati.
        await step('član premješta u sekciju', () => repo.setSection(glavni, null));
        await step('član komentariše', () => repo.addComment(glavni, uid2, 'Bob', 'Vidio'));
      }
      await step(
        'član pravi podzadatak',
        () async => repo.createTask(
          TaskItem(
            id: 'bob',
            projectId: pid,
            parentId: parent,
            title: 'Bobov dio',
            createdBy: uid2,
            assigneeIds: [uid2],
          ),
          'Bob',
        ),
      );
      await wait();
      final bob = d2.tree.byId(pid, 'bob');
      if (bob != null) await step('član završava svoj podzadatak', () => repo.toggleNow(bob, uid2, 'Bob', true));
      await step('poruka', () => repo.sendMessage(pid, uid2, 'Bob', 'Zdravo tim'));
      final msgs = await repo.recentMessages(pid);
      if (msgs.isNotEmpty) {
        await step('reakcija', () => repo.toggleReaction(pid, msgs.first, '👍', uid2));
        await step('odgovor', () => repo.sendMessage(pid, uid2, 'Bob', 'Evo', replyTo: msgs.first));
        final after = await repo.recentMessages(pid);
        check('reakcija zapisana', after.firstWhere((m) => m.id == msgs.first.id).reactions['👍']?.join(','), uid2);
        check('odgovor zapisan', after.first.replyToText, 'Zdravo tim');
      }
      await wait();
      final g = await repo.getTask(pid, parent);
      check('podzadaci nakon člana', '${g?.subDone}/${g?.subCount}', '1/2');
      check('komentar izbrojan', g?.commentCount, 2);
      check('sekcije nakon člana', d2.projectById(pid)?.sections.length, 2);
      check('brojač završenih', d2.projectById(pid)?.doneCount, 1);
    }
    check('drugi član: greška', d2.error, null);

    // Vlasnik: stavka u opisu, vlastito polje, premještanje i čišćenje.
    await FirebaseAuth.instance.signOut();
    d2.dispose();
    await FirebaseAuth.instance.signInWithEmailAndPassword(email: cred.user!.email!, password: 'lozinka123');
    final t = await repo.getTask(pid, parent);
    if (t != null) {
      await step('stavka u opisu', () => repo.setDescription(t, DescriptionLogic.toggle(t.description, 1)));
      await step('vrijednost polja', () => repo.setCustomValue(t, 'f', 'Plan'));
      final after = await repo.getTask(pid, parent);
      check('opis označen', after?.description, 'Opis\n[x] stavka');
      check('polje zapisano', after?.custom['f'], 'Plan');
    }
    final inboxTask = (await repo.allTasks(inbox.id)).first;
    await step('premještanje u projekat', () => repo.moveTask(inboxTask, pid));
    check('premješteni zadatak', (await repo.getTask(pid, inboxTask.id))?.title, 'Zadatak');
  } catch (e, st) {
    log('FAIL $e\n$st');
    _failures.add('izuzetak');
  }
  log(_failures.isEmpty ? 'RESULT PASS' : 'RESULT FAIL ${_failures.join(', ')}');
  log('DONE');
}

// Provjera podatkovnog sloja na Firebase emulatorima (samo za razvoj).
// Pokreće stvarni Repository i AppData protiv stvarnih sigurnosnih pravila.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:duha_app/firebase_options.dart';
import 'package:duha_app/logic/templates.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/sprint.dart';
import 'package:duha_app/models/task.dart';
import 'package:duha_app/services/app_data.dart';
import 'package:duha_app/services/repository.dart';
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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.web);
    FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8085);
    await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: false);

    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: 'a${DateTime.now().millisecondsSinceEpoch}@test.ba', password: 'lozinka123');
    final uid = cred.user!.uid;
    log('user $uid');
    final repo = Repository();
    repo.onWriteError = (e) {
      log('FAIL upis: $e');
      _failures.add('upis');
    };
    // Isti redoslijed kao u aplikaciji: AppData već prati prostore dok se
    // lični prostor tek pravi.
    final data = AppData(repo: repo, uid: uid, displayName: 'Ana');
    await repo.ensureUser(uid: uid, email: cred.user!.email, name: 'Ana', personalName: 'Lično');
    log('ensureUser ok');
    await Future<void>.delayed(const Duration(seconds: 2));
    final p = data.personal;
    log('spaces ${data.spaces.length} personal ${p?.id} error ${data.error}');
    if (p == null) {
      _failures.add('lični prostor');
      log('FAIL lični prostor nije napravljen');
      log('RESULT FAIL');
      log('DONE');
      return;
    }

    Future<void> step(String name, Future<Object?> Function() f) async {
      try {
        await f();
        log('$name ok');
      } catch (e) {
        log('FAIL $name: $e');
        _failures.add(name);
      }
    }

    String? projectId;
    await step('addProject', () async => projectId = await repo.addProject(p.id, 'Projekat', uid));
    await step('createTask', () async => repo.createTask(
        TaskItem(id: '', spaceId: p.id, title: 'Zadatak', projectId: projectId, createdBy: uid,
            dueDate: DateTime.now()),
        'Ana'));
    await step('saveHabit', () => repo.saveHabit(Habit(id: '', spaceId: p.id, name: 'Čitanje')));
    await step('saveGoal', () => repo.saveGoal(Goal(id: '', spaceId: p.id, title: 'Cilj', createdBy: uid,
        milestones: const [Milestone(text: 'Korak 1')])));
    String? groupId;
    await step('createGroup', () async => groupId = await repo.createGroup('Tim', uid, 'Ana'));
    await Future<void>.delayed(const Duration(seconds: 2));
    if (groupId != null) {
      await step('group task', () async => repo.createTask(
          TaskItem(id: '', spaceId: groupId!, title: 'Zajednički', createdBy: uid,
              type: TaskType.shared, assigneeIds: [uid], parts: {uid: const TaskPart()}),
          'Ana'));
      await step('group goal', () => repo.saveGoal(Goal(id: '', spaceId: groupId!, title: 'Timski cilj', createdBy: uid)));
      await step('group project', () => repo.addProject(groupId!, 'Timski projekat', uid));
    }
    await Future<void>.delayed(const Duration(seconds: 3));
    // Šablon, fokus i plan dana.
    await step('projekat iz šablona', () => repo.projectFromTemplate(p.id, uid, 'Ana', 'Audit',
        [for (final t in builtInTemplates.first.tasks) t.toMap('bs')]));
    await step('šablon u profilu', () => repo.saveTemplate(uid, 'Moj šablon', [
          {'title': 'A', 'offsetDays': 0, 'priority': 1},
        ]));
    await Future<void>.delayed(const Duration(seconds: 2));
    final firstTask = data.allOpenTasks.isEmpty ? null : data.allOpenTasks.first;
    if (firstTask != null) {
      await step('fokus minute', () => repo.addFocus(firstTask, 25));
      await step('plan dana', () => data.setMyDay([firstTask]));
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    check('plan dana', data.myDayTasks.length, 1);
    check('moji šabloni', data.templates.length, 1);
    check('fokus zapisan', data.allOpenTasks.firstWhere((t) => t.id == firstTask?.id).focusMinutes, 25);
    check('prostori', data.spaces.length, 2);
    check('otvoreni zadaci', data.allOpenTasks.length, 2 + builtInTemplates.first.tasks.length);
    check('projekti', data.allProjects.length, 3);
    check('ciljevi', data.allGoals.length, 2);
    check('navike', data.habits.length, 1);
    check('greška', data.error, null);
    if (groupId != null) {
      check('zadaci u novoj grupi', data.openIn(groupId!).length, 1);
      final code = data.spaceById(groupId!)?.inviteCode;
      await FirebaseAuth.instance.signOut();
      data.dispose();
      final c2 = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: 'b${DateTime.now().millisecondsSinceEpoch}@test.ba', password: 'lozinka123');
      final uid2 = c2.user!.uid;
      final d2 = AppData(repo: repo, uid: uid2, displayName: 'Bob');
      await repo.ensureUser(uid: uid2, email: c2.user!.email, name: 'Bob', personalName: 'Lično');
      await step('join', () => repo.joinByCode(code!, uid2, 'Bob'));
      await Future<void>.delayed(const Duration(seconds: 6));
      await step('poruka', () => repo.sendMessage(groupId!, uid2, 'Bob', 'Zdravo tim'));
      final msgs = await repo.recentMessages(groupId!);
      if (msgs.isNotEmpty) {
        await step('reakcija', () => repo.toggleReaction(groupId!, msgs.first, '👍', uid2));
        await step('odgovor', () => repo.sendMessage(groupId!, uid2, 'Bob', 'Evo', replyTo: msgs.first));
        final after = await repo.recentMessages(groupId!);
        check('reakcija zapisana', after.firstWhere((m) => m.id == msgs.first.id).reactions['👍']?.join(','), uid2);
        check('odgovor zapisan', after.first.replyToText, 'Zdravo tim');
      }
      check('drugi član: prostori', d2.spaces.length, 2);
      check('drugi član: zadaci grupe', d2.openIn(groupId!).length, 1);
      check('drugi član: projekti grupe', d2.projectsIn(groupId!).length, 1);
      check('drugi član: ciljevi', d2.allGoals.length, 1);
      check('drugi član: greška', d2.error, null);
    }
  } catch (e, st) {
    log('FAIL $e\n$st');
    _failures.add('izuzetak');
  }
  log(_failures.isEmpty ? 'RESULT PASS' : 'RESULT FAIL ${_failures.join(', ')}');
  log('DONE');
}

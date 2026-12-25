// Snimci ekrana za vizuelni pregled (ne pokreće se u CI).
// flutter test --update-goldens screenshots_test/screens_test.dart
import 'dart:io';

import 'package:duha_app/logic/habit_logic.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/sprint.dart';
import 'package:duha_app/models/task.dart';
import 'package:duha_app/screens/goals_screen.dart';
import 'package:duha_app/screens/space_screen.dart';
import 'package:duha_app/screens/sprint_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers/harness.dart';

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
    }
    await loader.load();
  }

  await load('Inter', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Inter-$w.ttf',
  ]);
  final exe = Platform.resolvedExecutable;
  final root = Platform.environment['FLUTTER_ROOT'] ??
      (exe.contains('/bin/cache/') ? exe.substring(0, exe.indexOf('/bin/cache/')) : '');
  await load('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

Future<String> seed(Harness h) async {
  final r = h.repo;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final p1 = await r.addProject('p_a', 'Akreditacija ISO 17025', 'a', color: 0xFF3949AB);
  r.createTask(TaskItem(id: '', spaceId: 'p_a', projectId: p1, title: 'Revizija procedure P2 Osoblje', createdBy: 'a', assigneeIds: const ['a'], priority: 3, dueDate: today.subtract(const Duration(days: 1)), tags: const ['PUK']), 'Amra');
  r.createTask(TaskItem(id: '', spaceId: 'p_a', title: 'Sastanak s timom za kvalitet', createdBy: 'a', assigneeIds: const ['a'], priority: 2, dueDate: DateTime(today.year, today.month, today.day, 10, 30), hasDueTime: true), 'Amra');
  r.createTask(TaskItem(id: '', spaceId: 'p_a', projectId: p1, title: 'Pripremiti dokaze za audit', createdBy: 'a', assigneeIds: const ['a'], dueDate: today, checklist: const [ChecklistItem(text: 'a', done: true), ChecklistItem(text: 'b')]), 'Amra');
  r.createTask(TaskItem(id: '', spaceId: 'p_a', title: 'Kupiti poklon za Ninu', createdBy: 'a', assigneeIds: const ['a'], priority: 0, tags: const ['lično']), 'Amra');

  final sid = await r.createGroup('Laboratorij KSSM', 'a', 'Amra Hodžić', color: 0xFF0E7C66);
  final code = (await h.db.collection('spaces').doc(sid).get()).data()!['inviteCode'] as String;
  await r.joinByCode(code, 'b', 'Belma Kovač');
  await r.joinByCode(code, 'c', 'Emir Delić');
  final gp = await r.addProject(sid, 'GMO kvantifikacija', 'a', color: 0xFFF4511E);
  final sp = await r.saveSprint(Sprint(id: '', spaceId: sid, name: 'Sprint 4', goal: 'Završiti validaciju metode i pripremiti izvještaj za audit.', start: today.subtract(const Duration(days: 6)), end: today.add(const Duration(days: 7)), status: SprintStatus.active));
  r.createTask(TaskItem(id: 's1', spaceId: sid, projectId: gp, sprintId: sp, title: 'Godišnji izvještaj laboratorije', createdBy: 'a', type: TaskType.shared, assigneeIds: const ['a', 'b', 'c'], parts: const {'a': TaskPart(), 'b': TaskPart(done: true), 'c': TaskPart(done: true)}, dueDate: today, priority: 2, commentCount: 3), 'Amra');
  r.createTask(TaskItem(id: 's2', spaceId: sid, projectId: gp, sprintId: sp, title: 'Kalibracija Mx3005P', createdBy: 'b', assigneeIds: const ['b'], status: TaskStatus.inProgress, dueDate: today.add(const Duration(days: 2))), 'Belma');
  r.createTask(TaskItem(id: 's3', spaceId: sid, sprintId: sp, title: 'Naručiti reagense', createdBy: 'c', type: TaskType.anyone, dueDate: today.add(const Duration(days: 1)), priority: 1), 'Emir');
  for (final (id, title, days) in [('d1', 'Verifikacija prajmera', 5), ('d2', 'Kontrolna karta Ct', 3), ('d3', 'Interni audit SOP3', 1)]) {
    await h.db.collection('spaces').doc(sid).collection('tasks').doc(id).set({
      ...TaskItem(id: id, spaceId: sid, projectId: gp, sprintId: sp, title: title, createdBy: 'a', assigneeIds: const ['a']).toMap(),
      'status': 'done', 'completedAt': today.subtract(Duration(days: days)), 'completedBy': 'a',
    });
  }
  await h.db.collection('spaces').doc(sid).collection('projects').doc(gp).update({'taskCount': 5, 'doneCount': 3});
  await h.db.collection('spaces').doc('p_a').collection('projects').doc(p1).update({'taskCount': 6, 'doneCount': 4});
  for (final (who, name, text, m) in [
    ('b', 'Belma Kovač', 'Završila sam svoj dio izvještaja.', 4),
    ('c', 'Emir Delić', 'I ja, ostala je samo uvodna strana 🙂', 3),
    ('a', 'Amra Hodžić', 'Super, završavam danas do 14h.', 1),
  ]) {
    await h.db.collection('spaces').doc(sid).collection('messages').add({
      'authorId': who, 'authorName': name, 'text': text, 'mentions': <String>[], 'createdAt': now.subtract(Duration(minutes: m * 7)),
    });
  }

  Set<String> logDays(int n, {List<int> skip = const []}) => {
        for (var i = 1; i <= n; i++)
          if (!skip.contains(i)) HabitLogic.key(today.subtract(Duration(days: i))),
      };
  for (final (name, emoji, color, log, days) in [
    ('Čitanje 20 minuta', '📚', 0xFF3949AB, logDays(60, skip: [9, 23, 31]), const [1, 2, 3, 4, 5, 6, 7]),
    ('Šetnja 8000 koraka', '🏃', 0xFF0E7C66, {...logDays(12), HabitLogic.key(today)}, const [1, 2, 3, 4, 5, 6, 7]),
    ('Trening', '💪', 0xFFF4511E, logDays(40, skip: [2, 4, 6, 9, 11, 13, 16, 18, 20]), const [1, 3, 5]),
  ]) {
    await h.db.collection('spaces').doc('p_a').collection('habits').add({
      ...Habit(id: '', spaceId: 'p_a', name: name, emoji: emoji, colorValue: color, days: days).toMap(),
      'log': {for (final k in log) k: true},
      'createdAt': today.subtract(const Duration(days: 90)),
    });
  }
  await r.saveGoal(Goal(id: '', spaceId: 'p_a', title: 'Akreditovati 3 nove metode', targetDate: today.add(const Duration(days: 120)), projectIds: [p1], milestones: const [Milestone(text: 'Validacija', done: true), Milestone(text: 'Verifikacija'), Milestone(text: 'Audit')], colorValue: 0xFF3949AB));
  await r.saveGoal(Goal(id: '', spaceId: sid, title: 'Laboratorij bez neusklađenosti', targetDate: today.add(const Duration(days: 200)), projectIds: [gp], colorValue: 0xFF0E7C66));
  return sid;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
  await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    await loadFonts();
  });

  Future<void> shot(WidgetTester t, String name, {Size size = const Size(390, 844), ThemeMode theme = ThemeMode.light,
      Widget Function(String sid)? home, String? tab}) async {
    t.view.physicalSize = size * 2.5;
    t.view.devicePixelRatio = 2.5;
    final h = await Harness.create(theme: theme);
    final sid = await seed(h);
    await t.pumpWidget(home == null ? h.app() : h.app(home: home(sid)));
    await settle(t);
    if (tab != null) {
      await t.tap(find.text(tab).last);
      await settle(t);
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
    await t.pumpWidget(const SizedBox());
    await t.pump();
    t.view.reset();
  }

  testWidgets('danas', (t) => shot(t, '01_danas'));
  testWidgets('danas tamno', (t) => shot(t, '02_danas_tamno', theme: ThemeMode.dark));
  testWidgets('navike', (t) => shot(t, '03_navike', tab: 'Navike'));
  testWidgets('projekti', (t) => shot(t, '04_projekti', tab: 'Projekti'));
  testWidgets('ciljevi', (t) => shot(t, '05_ciljevi', tab: 'Ciljevi'));
  testWidgets('kalendar', (t) => shot(t, '06_kalendar', tab: 'Kalendar'));
  testWidgets('grupa tabla', (t) => shot(t, '07_grupa', home: (sid) => SpaceScreen(spaceId: sid)));
  testWidgets('chat', (t) => shot(t, '08_chat', home: (sid) => SpaceScreen(spaceId: sid, initialTab: 'chat')));
  testWidgets('racunar', (t) => shot(t, '09_racunar', size: const Size(1366, 820)));
  testWidgets('ciljevi detalj', (t) => shot(t, '10_ciljevi_ekran', home: (_) => const GoalsScreen()));
  testWidgets('sprint', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2.5;
    t.view.devicePixelRatio = 2.5;
    final h = await Harness.create();
    final sid = await seed(h);
    final sprints = await h.db.collection('spaces').doc(sid).collection('sprints').get();
    await t.pumpWidget(h.app(home: SprintScreen(spaceId: sid, sprintId: sprints.docs.first.id)));
    await settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/11_sprint.png'));
    await t.pumpWidget(const SizedBox());
    t.view.reset();
  });
}

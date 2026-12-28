// Snimci ekrana za vizuelni pregled (ne pokreće se u CI).
// flutter test --update-goldens screenshots_test/screens_test.dart
import 'dart:io';

import 'package:duha_app/logic/habit_logic.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/sprint.dart';
import 'package:duha_app/models/task.dart';
import 'package:duha_app/screens/auth_screen.dart';
import 'package:duha_app/screens/contacts_screen.dart';
import 'package:duha_app/screens/focus_screen.dart';
import 'package:duha_app/screens/goals_screen.dart';
import 'package:duha_app/screens/search_screen.dart';
import 'package:duha_app/screens/stats_screen.dart';
import 'package:duha_app/screens/templates_screen.dart';
import 'package:duha_app/ui/day_arc.dart';
import 'package:duha_app/screens/settings_screen.dart';
import 'package:duha_app/screens/space_screen.dart';
import 'package:duha_app/screens/sprint_screen.dart';
import 'package:duha_app/screens/task_detail_screen.dart';
import 'package:duha_app/screens/task_editor_screen.dart';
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
  await load('Bricolage', [
    for (final w in ['SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/BricolageGrotesque-$w.ttf',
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
      if (who == 'c') 'reactions': {'👍': ['a', 'b'], '✅': ['a']},
      if (who == 'a') 'replyTo': {'id': 'x', 'author': 'Emir Delić', 'text': 'I ja, ostala je samo uvodna strana 🙂'},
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
    final n = DateTime.now();
    DayHeader.debugClock = () => DateTime(n.year, n.month, n.day, 10, 40);
    await initializeDateFormatting();
    await loadFonts();
  });

  Future<void> shot(WidgetTester t, String name, {Size size = const Size(390, 844), ThemeMode theme = ThemeMode.light,
      Widget Function(String sid)? home, String? tab, String lang = 'bs', double keyboard = 0,
      Future<void> Function(WidgetTester t)? then, bool seedData = true, double textScale = 1,
      String palette = 'tirkiz'}) async {
    t.view.physicalSize = size * 2.5;
    t.view.devicePixelRatio = 2.5;
    t.platformDispatcher.textScaleFactorTestValue = textScale;
    final h = await Harness.create(theme: theme, lang: lang, palette: palette);
    final sid = seedData ? await seed(h) : 'p_a';
    await t.pumpWidget(home == null ? h.app() : h.app(home: home(sid)));
    await settle(t);
    if (tab != null) {
      await t.tap(find.text(tab).last);
      await settle(t);
    }
    if (then != null) {
      await then(t);
      await settle(t);
    }
    if (keyboard > 0) {
      t.view.viewInsets = FakeViewPadding(bottom: keyboard * 2.5);
      await settle(t);
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
    await t.pumpWidget(const SizedBox());
    await t.pump();
    t.view.reset();
    t.platformDispatcher.clearTextScaleFactorTestValue();
  }

  // Sve teme boja, svijetlo i tamno.
  for (final p in ['tirkiz', 'sljiva', 'ponoc', 'zora']) {
    for (final m in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('t $p ${m.name}', (t) => shot(t, 't_${p}_${m.name}', size: const Size(390, 844), theme: m, palette: p));
    }
  }

  // Pregled problema s Androida: uži ekran, oba jezika, tastatura.
  const phone = Size(360, 760);
  for (final lang in ['bs', 'en']) {
    final tabs = lang == 'bs'
        ? ['Danas', 'Kalendar', 'Navike', 'Projekti', 'Ciljevi']
        : ['Today', 'Calendar', 'Habits', 'Projects', 'Goals'];
    for (var i = 0; i < tabs.length; i++) {
      testWidgets('r $lang $i', (t) => shot(t, 'r_${lang}_${i}_${tabs[i]}', size: phone, lang: lang,
          tab: i == 0 ? null : tabs[i]));
    }
    testWidgets('r $lang prazno navike', (t) => shot(t, 'r_${lang}_prazno_navike', size: phone, lang: lang,
        tab: tabs[2], seedData: false));
    testWidgets('r $lang prazno ciljevi', (t) => shot(t, 'r_${lang}_prazno_ciljevi', size: phone, lang: lang,
        tab: tabs[4], seedData: false));
    testWidgets('r $lang projekat tastatura', (t) => shot(t, 'r_${lang}_projekat_tastatura', size: phone,
        lang: lang, tab: tabs[3], keyboard: 290, then: (t) async {
          await t.tap(find.text(lang == 'bs' ? 'Novi projekat' : 'New project').first);
        }));
    for (var i = 0; i < tabs.length; i++) {
      testWidgets('s $lang $i', (t) => shot(t, 's_${lang}_${i}_${tabs[i]}', size: phone, lang: lang,
          textScale: 1.3, tab: i == 0 ? null : tabs[i]));
    }
    testWidgets('s $lang postavke', (t) => shot(t, 's_${lang}_postavke', size: phone, lang: lang,
        textScale: 1.3, home: (_) => const SettingsScreen()));
    testWidgets('s $lang grupa', (t) => shot(t, 's_${lang}_grupa', size: phone, lang: lang,
        textScale: 1.3, home: (sid) => SpaceScreen(spaceId: sid)));
    testWidgets('r $lang zadatak grupa', (t) => shot(t, 'r_${lang}_zadatak_grupa', size: const Size(360, 1500),
        lang: lang, home: (sid) => TaskEditorScreen(spaceId: sid)));
    testWidgets('r $lang kalendar mjesec', (t) => shot(t, 'r_${lang}_kalendar_mjesec', size: phone, lang: lang,
        tab: tabs[1], then: (t) async => t.tap(find.byTooltip(lang == 'bs' ? 'Prikaži cijeli mjesec' : 'Show whole month'))));
    testWidgets('r $lang detalj', (t) => shot(t, 'r_${lang}_detalj', size: phone, lang: lang,
        home: (sid) => TaskDetailScreen(spaceId: sid, taskId: 's1')));
    testWidgets('r $lang postavke', (t) => shot(t, 'r_${lang}_postavke', size: phone, lang: lang,
        home: (_) => const SettingsScreen()));
  }

  // Nove funkcije.
  testWidgets('n pretraga', (t) => shot(t, 'n_pretraga', size: const Size(390, 844), home: (_) => const SearchScreen(),
      then: (t) async => t.enterText(find.byType(TextField), 'izvje')));
  testWidgets('n fokus', (t) => shot(t, 'n_fokus', size: const Size(390, 844),
      home: (sid) => FocusScreen(task: TaskItem(id: 's1', spaceId: sid, title: 'Godišnji izvještaj laboratorije', createdBy: 'a', focusMinutes: 50))));
  testWidgets('n statistika', (t) => shot(t, 'n_statistika', size: const Size(390, 844), home: (_) => const StatsScreen()));
  testWidgets('n kontakti', (t) => shot(t, 'n_kontakti', size: const Size(390, 844), home: (_) => const ContactsScreen()));
  testWidgets('n sabloni', (t) => shot(t, 'n_sabloni', size: const Size(390, 844), home: (_) => const TemplatesScreen()));
  testWidgets('n prijava', (t) => shot(t, 'n_prijava', size: const Size(390, 844), home: (_) => const AuthScreen(), seedData: false));
  testWidgets('n plan', (t) => shot(t, 'n_plan', size: const Size(390, 844),
      then: (t) async => t.tap(find.text('Isplaniraj'))));
  testWidgets('n chat', (t) => shot(t, 'n_chat', size: const Size(390, 844),
      home: (sid) => SpaceScreen(spaceId: sid, initialTab: 'chat')));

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

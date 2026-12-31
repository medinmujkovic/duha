// Snimci ekrana za vizuelni pregled (ne pokreće se u CI).
// flutter test --update-goldens screenshots_test/screens_test.dart
import 'dart:io';

import 'package:duha_app/logic/rewards.dart';
import 'package:duha_app/screens/rewards_screen.dart';
import 'package:duha_app/screens/widget_settings_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:duha_app/logic/habit_logic.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/project.dart';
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
import 'package:duha_app/screens/project_screen.dart';
import 'package:duha_app/screens/project_fields_screen.dart';
import 'package:duha_app/screens/tags_screen.dart';
import 'package:duha_app/screens/sprint_screen.dart';
import 'package:duha_app/screens/task_detail_screen.dart';
import 'package:duha_app/screens/task_editor_screen.dart';
import 'package:duha_app/services/repository.dart';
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
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      (exe.contains('/bin/cache/') ? exe.substring(0, exe.indexOf('/bin/cache/')) : '');
  await load('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

/// Lični projekat iz zadnjeg [seed] (za snimke ekrana projekta).
late String seededPersonal;

Future<String> seed(Harness h) async {
  final r = h.repo;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  Future<String> sectionIn(String pid, String name) async => r.addSection((await h.project(pid))!, name);

  // Lični projekat sa sekcijama, podzadacima i opisom sa stavkama.
  final p1 = await r.createProject(
    name: 'Akreditacija ISO 17025',
    uid: 'a',
    memberName: 'Amra Hodžić',
    emoji: '🔬',
    color: 0xFF3949AB,
  );
  seededPersonal = p1;
  final prep = await sectionIn(p1, 'Priprema');
  final docs = await sectionIn(p1, 'Dokumentacija');
  await r.setFields(p1, const [
    CustomField(id: 'faza', name: 'Faza', type: FieldType.select, options: ['Plan', 'Rad', 'Provjera']),
    CustomField(id: 'sati', name: 'Sati', type: FieldType.number),
  ]);
  final rev = r.createTask(
    TaskItem(
      id: '',
      projectId: p1,
      sectionId: docs,
      title: 'Revizija procedure P2 Osoblje',
      createdBy: 'a',
      assigneeIds: const ['a'],
      priority: 3,
      dueDate: today.subtract(const Duration(days: 1)),
      tags: const ['PUK'],
      estimateMinutes: 90,
      custom: const {'faza': 'Rad'},
    ),
    'Amra',
  );
  r.createTask(
    TaskItem(
      id: '',
      projectId: p1,
      sectionId: docs,
      parentId: rev,
      title: 'Uskladiti s klauzulom 6.2',
      createdBy: 'a',
      assigneeIds: const ['a'],
      dueDate: today,
    ),
    'Amra',
  );
  r.createTask(
    TaskItem(
      id: '',
      projectId: p1,
      sectionId: docs,
      parentId: rev,
      title: 'Pregled s rukovodiocem',
      createdBy: 'a',
      assigneeIds: const ['a'],
    ),
    'Amra',
  );
  final audit = r.createTask(
    TaskItem(
      id: 'audit',
      projectId: p1,
      sectionId: prep,
      title: 'Pripremiti dokaze za audit',
      createdBy: 'a',
      assigneeIds: const ['a'],
      dueDate: today,
      estimateMinutes: 60,
      reminders: const [0, 60],
      description:
          'Dokazi po klauzulama:\n[x] Obuke osoblja\n[x] Umjeravanje opreme\n[ ] Kontrolne karte\n[ ] PT rezultati',
      tags: const ['audit'],
    ),
    'Amra',
  );
  r.createTask(
    TaskItem(
      id: '',
      projectId: p1,
      sectionId: prep,
      parentId: audit,
      title: 'Izvještaji o umjeravanju',
      createdBy: 'a',
      assigneeIds: const ['a'],
    ),
    'Amra',
  );
  r.createTask(
    TaskItem(
      id: '',
      projectId: p1,
      sectionId: prep,
      title: 'Interni audit SOP3',
      createdBy: 'a',
      assigneeIds: const ['a'],
      dueDate: today.add(const Duration(days: 4)),
      blockedBy: [audit],
    ),
    'Amra',
  );

  // Inbox
  r.createTask(
    TaskItem(
      id: '',
      projectId: 'p_a',
      title: 'Sastanak s timom za kvalitet',
      createdBy: 'a',
      assigneeIds: const ['a'],
      priority: 2,
      dueDate: DateTime(today.year, today.month, today.day, 10, 30),
      hasDueTime: true,
      endDate: DateTime(today.year, today.month, today.day, 11, 30),
      estimateMinutes: 60,
    ),
    'Amra',
  );
  r.createTask(
    TaskItem(
      id: '',
      projectId: 'p_a',
      title: 'Kupiti poklon za Ninu',
      createdBy: 'a',
      assigneeIds: const ['a'],
      priority: 0,
      tags: const ['lično'],
    ),
    'Amra',
  );
  await r.setTagStyle('a', 'PUK', color: 0xFF3949AB, emoji: '📘');
  await r.setTagStyle('a', 'lično', color: 0xFFD81B60, emoji: '🎁');
  await r.setTagStyle('a', 'audit', color: 0xFFF4511E, emoji: '🔎');

  // Podijeljeni projekat
  final sid = await r.createProject(
    name: 'Laboratorij KSSM',
    uid: 'a',
    memberName: 'Amra Hodžić',
    emoji: '🧬',
    color: 0xFF0E7C66,
  );
  final code = (await h.project(sid))!.inviteCode!;
  await r.joinByCode(code, 'b', 'Belma Kovač');
  await r.joinByCode(code, 'c', 'Emir Delić');
  final gmo = await sectionIn(sid, 'GMO kvantifikacija');
  final nab = await sectionIn(sid, 'Nabavka');
  final sp = await r.saveSprint(
    Sprint(
      id: '',
      projectId: sid,
      name: 'Sprint 4',
      goal: 'Završiti validaciju metode i pripremiti izvještaj za audit.',
      start: today.subtract(const Duration(days: 6)),
      end: today.add(const Duration(days: 7)),
      status: SprintStatus.active,
    ),
  );
  r.createTask(
    TaskItem(
      id: 's1',
      projectId: sid,
      sectionId: gmo,
      sprintId: sp,
      title: 'Godišnji izvještaj laboratorije',
      createdBy: 'a',
      type: TaskType.shared,
      assigneeIds: const ['a', 'b', 'c'],
      parts: const {'a': TaskPart(), 'b': TaskPart(done: true), 'c': TaskPart(done: true)},
      dueDate: today,
      priority: 2,
      description: 'Svako piše svoj dio.\n[x] Uvod\n[ ] Rezultati',
    ),
    'Amra',
  );
  r.createTask(
    TaskItem(
      id: 's2',
      projectId: sid,
      sectionId: gmo,
      sprintId: sp,
      title: 'Kalibracija Mx3005P',
      createdBy: 'b',
      assigneeIds: const ['b'],
      status: TaskStatus.inProgress,
      dueDate: today.add(const Duration(days: 2)),
    ),
    'Belma',
  );
  r.createTask(
    TaskItem(
      id: 's3',
      projectId: sid,
      sectionId: nab,
      sprintId: sp,
      title: 'Naručiti reagense',
      createdBy: 'c',
      type: TaskType.anyone,
      dueDate: today.add(const Duration(days: 1)),
      priority: 1,
    ),
    'Emir',
  );
  for (final (id, title, days) in [
    ('d1', 'Verifikacija prajmera', 5),
    ('d2', 'Kontrolna karta Ct', 3),
    ('d3', 'Interni audit SOP3', 1),
  ]) {
    await h.db.collection('spaces').doc(sid).collection('tasks').doc(id).set({
      ...TaskItem(
        id: id,
        projectId: sid,
        sectionId: gmo,
        sprintId: sp,
        title: title,
        createdBy: 'a',
        assigneeIds: const ['a'],
      ).toMap(),
      'status': 'done',
      'completedAt': today.subtract(Duration(days: days)),
      'completedBy': 'a',
    });
  }
  await h.db.collection('spaces').doc(sid).update({'taskCount': 6, 'doneCount': 3});
  await h.db.collection('spaces').doc(p1).update({'taskCount': 8, 'doneCount': 2});
  await r.createProject(name: 'Kuća', uid: 'a', memberName: 'Amra Hodžić', emoji: '🏠', color: 0xFFF4511E);
  for (final (who, name, text, m) in [
    ('b', 'Belma Kovač', 'Završila sam svoj dio izvještaja.', 4),
    ('c', 'Emir Delić', 'I ja, ostala je samo uvodna strana 🙂', 3),
    ('a', 'Amra Hodžić', 'Super, završavam danas do 14h.', 1),
  ]) {
    await h.db.collection('spaces').doc(sid).collection('messages').add({
      'authorId': who,
      'authorName': name,
      'text': text,
      'mentions': <String>[],
      'createdAt': now.subtract(Duration(minutes: m * 7)),
      if (who == 'c')
        'reactions': {
          '👍': ['a', 'b'],
          '✅': ['a'],
        },
      if (who == 'a') 'replyTo': {'id': 'x', 'author': 'Emir Delić', 'text': 'I ja, ostala je samo uvodna strana 🙂'},
    });
  }

  Set<String> logDays(int n, {List<int> skip = const []}) => {
    for (var i = 1; i <= n; i++)
      if (!skip.contains(i)) HabitLogic.key(today.subtract(Duration(days: i))),
  };
  for (final (name, emoji, color, log, days, cat) in [
    (
      'Čitanje 20 minuta',
      '📚',
      0xFF3949AB,
      logDays(60, skip: [9, 23, 31]),
      const [1, 2, 3, 4, 5, 6, 7],
      HabitCategory.learning,
    ),
    (
      'Šetnja 8000 koraka',
      '🏃',
      0xFF0E7C66,
      {...logDays(12), HabitLogic.key(today)},
      const [1, 2, 3, 4, 5, 6, 7],
      HabitCategory.health,
    ),
    (
      'Trening',
      '💪',
      0xFFF4511E,
      logDays(40, skip: [2, 4, 6, 9, 11, 13, 16, 18, 20]),
      const [1, 3, 5],
      HabitCategory.fitness,
    ),
  ]) {
    await h.db.collection('spaces').doc('p_a').collection('habits').add({
      ...Habit(
        id: '',
        projectId: 'p_a',
        name: name,
        emoji: emoji,
        colorValue: color,
        days: days,
        category: cat,
      ).toMap(),
      'log': {for (final k in log) k: true},
      'createdAt': today.subtract(const Duration(days: 90)),
    });
  }
  // Komentari na zajedničkom zadatku (jedan ispravljen).
  for (final (i, who, name, text) in [
    (0, 'b', 'Belma Kovač', 'Poslala sam svoj dio, provjerite tabelu 3.'),
    (1, 'a', 'Amra Hodžić', 'Hvala! Dodala sam grafikon za PT rezultate.'),
  ]) {
    await h.db.collection('spaces').doc(sid).collection('tasks').doc('s1').collection('comments').add({
      'authorId': who,
      'authorName': name,
      'text': text,
      'createdAt': today.add(Duration(hours: 8 + i)),
      if (i == 1) 'editedAt': today.add(const Duration(hours: 10)),
    });
  }

  // Nagrade: bodovi i zadnjih nekoliko sedmica rada.
  await h.db.collection('users').doc('a').set({
    'score': {
      'points': 640,
      'done': 57,
      'early': 4,
      'focus': 320,
      'days': {
        for (var i = 1; i <= 60; i++)
          if (i % 7 != 3) Rewards.dayKey(today.subtract(Duration(days: i))): 2 + (i * 5) % 6,
        Rewards.dayKey(today): 3,
      },
    },
  }, SetOptions(merge: true));
  await r.saveGoal(
    Goal(
      id: '',
      projectId: 'p_a',
      title: 'Akreditovati 3 nove metode',
      targetDate: today.add(const Duration(days: 120)),
      projectIds: [p1],
      milestones: const [
        Milestone(text: 'Validacija', done: true),
        Milestone(text: 'Verifikacija'),
        Milestone(text: 'Audit'),
      ],
      colorValue: 0xFF3949AB,
    ),
  );
  await r.saveGoal(
    Goal(
      id: '',
      projectId: sid,
      title: 'Laboratorij bez neusklađenosti',
      targetDate: today.add(const Duration(days: 200)),
      projectIds: [sid],
      colorValue: 0xFF0E7C66,
    ),
  );
  return sid;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
  await t.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 20),
  );
}

void main() {
  setUpAll(() async {
    final n = DateTime.now();
    DayHeader.debugClock = () => DateTime(n.year, n.month, n.day, 10, 40);
    await initializeDateFormatting();
    await loadFonts();
  });

  Future<void> shot(
    WidgetTester t,
    String name, {
    Size size = const Size(390, 844),
    ThemeMode theme = ThemeMode.light,
    Widget Function(String sid)? home,
    String? tab,
    String lang = 'bs',
    double keyboard = 0,
    Future<void> Function(WidgetTester t)? then,
    bool seedData = true,
    double textScale = 1,
    String palette = 'tirkiz',
  }) async {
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
      testWidgets(
        't $p ${m.name}',
        (t) => shot(t, 't_${p}_${m.name}', size: const Size(390, 844), theme: m, palette: p),
      );
    }
  }

  // Pregled problema s Androida: uži ekran, oba jezika, tastatura.
  const phone = Size(360, 760);
  for (final lang in ['bs', 'en']) {
    final tabs = lang == 'bs'
        ? ['Danas', 'Kalendar', 'Navike', 'Projekti', 'Ciljevi']
        : ['Today', 'Calendar', 'Habits', 'Projects', 'Goals'];
    for (var i = 0; i < tabs.length; i++) {
      testWidgets(
        'r $lang $i',
        (t) => shot(t, 'r_${lang}_${i}_${tabs[i]}', size: phone, lang: lang, tab: i == 0 ? null : tabs[i]),
      );
    }
    testWidgets(
      'r $lang prazno navike',
      (t) => shot(t, 'r_${lang}_prazno_navike', size: phone, lang: lang, tab: tabs[2], seedData: false),
    );
    testWidgets(
      'r $lang prazno ciljevi',
      (t) => shot(t, 'r_${lang}_prazno_ciljevi', size: phone, lang: lang, tab: tabs[4], seedData: false),
    );
    testWidgets(
      'r $lang projekat tastatura',
      (t) => shot(
        t,
        'r_${lang}_projekat_tastatura',
        size: phone,
        lang: lang,
        tab: tabs[3],
        keyboard: 290,
        then: (t) async {
          await t.tap(find.text(lang == 'bs' ? 'Novi projekat' : 'New project').first);
        },
      ),
    );
    for (var i = 0; i < tabs.length; i++) {
      testWidgets(
        's $lang $i',
        (t) =>
            shot(t, 's_${lang}_${i}_${tabs[i]}', size: phone, lang: lang, textScale: 1.3, tab: i == 0 ? null : tabs[i]),
      );
    }
    testWidgets(
      's $lang postavke',
      (t) =>
          shot(t, 's_${lang}_postavke', size: phone, lang: lang, textScale: 1.3, home: (_) => const SettingsScreen()),
    );
    testWidgets(
      's $lang grupa',
      (t) => shot(
        t,
        's_${lang}_grupa',
        size: phone,
        lang: lang,
        textScale: 1.3,
        home: (sid) => ProjectScreen(projectId: sid),
      ),
    );
    testWidgets(
      'r $lang zadatak grupa',
      (t) => shot(
        t,
        'r_${lang}_zadatak_grupa',
        size: const Size(360, 1500),
        lang: lang,
        home: (sid) => TaskEditorScreen(projectId: sid),
      ),
    );
    testWidgets(
      'r $lang kalendar mjesec',
      (t) => shot(
        t,
        'r_${lang}_kalendar_mjesec',
        size: phone,
        lang: lang,
        tab: tabs[1],
        then: (t) async => t.tap(find.byTooltip(lang == 'bs' ? 'Prikaži cijeli mjesec' : 'Show whole month')),
      ),
    );
    testWidgets(
      'r $lang detalj',
      (t) => shot(
        t,
        'r_${lang}_detalj',
        size: phone,
        lang: lang,
        home: (sid) => TaskDetailScreen(projectId: sid, taskId: 's1'),
      ),
    );
    testWidgets(
      'r $lang postavke',
      (t) => shot(t, 'r_${lang}_postavke', size: phone, lang: lang, home: (_) => const SettingsScreen()),
    );
  }

  // Nove funkcije.
  testWidgets(
    'n pretraga',
    (t) => shot(
      t,
      'n_pretraga',
      size: const Size(390, 844),
      home: (_) => const SearchScreen(),
      then: (t) async => t.enterText(find.byType(TextField), 'izvje'),
    ),
  );
  testWidgets(
    'n fokus',
    (t) => shot(
      t,
      'n_fokus',
      size: const Size(390, 844),
      home: (sid) => FocusScreen(
        task: TaskItem(
          id: 's1',
          projectId: sid,
          title: 'Godišnji izvještaj laboratorije',
          createdBy: 'a',
          focusMinutes: 50,
        ),
      ),
    ),
  );
  testWidgets(
    'n statistika',
    (t) => shot(t, 'n_statistika', size: const Size(390, 844), home: (_) => const StatsScreen()),
  );
  testWidgets(
    'n kontakti',
    (t) => shot(t, 'n_kontakti', size: const Size(390, 844), home: (_) => const ContactsScreen()),
  );
  testWidgets(
    'n sabloni',
    (t) => shot(t, 'n_sabloni', size: const Size(390, 844), home: (_) => const TemplatesScreen()),
  );
  testWidgets(
    'n prijava',
    (t) => shot(t, 'n_prijava', size: const Size(390, 844), home: (_) => const AuthScreen(), seedData: false),
  );
  testWidgets(
    'n plan',
    (t) => shot(t, 'n_plan', size: const Size(390, 844), then: (t) async => t.tap(find.text('Isplanirajte dan'))),
  );
  testWidgets(
    'n chat',
    (t) => shot(
      t,
      'n_chat',
      size: const Size(390, 844),
      home: (sid) => ProjectScreen(projectId: sid, initialTab: 'chat'),
    ),
  );

  // v5
  testWidgets(
    'v projekat',
    (t) => shot(
      t,
      'v5_projekat',
      size: const Size(390, 1100),
      home: (_) => ProjectScreen(projectId: seededPersonal),
    ),
  );
  testWidgets(
    'v projekat tamno',
    (t) => shot(
      t,
      'v5_projekat_tamno',
      size: const Size(390, 1100),
      theme: ThemeMode.dark,
      palette: 'ponoc',
      home: (_) => ProjectScreen(projectId: seededPersonal),
    ),
  );
  testWidgets(
    'v ploca',
    (t) => shot(
      t,
      'v5_ploca',
      home: (_) => ProjectScreen(projectId: seededPersonal),
      then: (t) async => t.tap(find.byIcon(Icons.view_kanban_outlined)),
    ),
  );
  testWidgets(
    'v grupisanje',
    (t) => shot(
      t,
      'v5_grupisanje',
      home: (_) => ProjectScreen(projectId: seededPersonal),
      then: (t) async => t.tap(find.text('Po sekciji')),
    ),
  );
  testWidgets(
    'v podijeljeni',
    (t) => shot(
      t,
      'v5_podijeljeni',
      size: const Size(390, 1000),
      home: (sid) => ProjectScreen(projectId: sid),
    ),
  );
  testWidgets(
    'v detalj',
    (t) => shot(
      t,
      'v5_detalj',
      size: const Size(390, 1500),
      home: (_) => TaskDetailScreen(projectId: seededPersonal, taskId: 'audit'),
    ),
  );
  testWidgets(
    'v detalj tamno',
    (t) => shot(
      t,
      'v5_detalj_tamno',
      size: const Size(390, 1500),
      theme: ThemeMode.dark,
      home: (_) => TaskDetailScreen(projectId: seededPersonal, taskId: 'audit'),
    ),
  );
  testWidgets(
    'v editor',
    (t) => shot(
      t,
      'v5_editor',
      size: const Size(390, 1700),
      home: (_) => TaskEditorScreen(projectId: seededPersonal),
    ),
  );
  testWidgets(
    'v brzi unos',
    (t) => shot(t, 'v5_brzi_unos', keyboard: 300, then: (t) async => t.tap(find.text('Šta treba uraditi?'))),
  );
  testWidgets('v oznake', (t) => shot(t, 'v5_oznake', home: (_) => const TagsScreen()));
  testWidgets('v polja', (t) => shot(t, 'v5_polja', home: (_) => ProjectFieldsScreen(projectId: seededPersonal)));
  testWidgets(
    'v emoji',
    (t) => shot(t, 'v5_emoji', tab: 'Projekti', then: (t) async => t.tap(find.text('Novi projekat').first)),
  );
  // v6
  testWidgets('v6 danas', (t) => shot(t, 'v6_danas', size: const Size(390, 1300)));
  testWidgets('v6 danas tamno', (t) => shot(t, 'v6_danas_tamno', size: const Size(390, 1300), theme: ThemeMode.dark));
  testWidgets(
    'v6 uredi danas',
    (t) => shot(t, 'v6_uredi_danas', then: (t) async => t.tap(find.byTooltip('Uredi ekran Danas'))),
  );
  testWidgets(
    'v6 brzi unos',
    (t) => shot(
      t,
      'v6_brzi_unos',
      keyboard: 300,
      then: (t) async {
        await t.tap(find.text('Šta treba uraditi?'));
        await settle(t);
        await t.enterText(find.byType(TextField).first, 'Pripremiti izvještaj sutra 9h #lab !visok');
      },
    ),
  );
  testWidgets(
    'v6 raspored',
    (t) => shot(
      t,
      'v6_raspored',
      size: const Size(390, 1300),
      home: (_) => TaskDetailScreen(projectId: seededPersonal, taskId: 'audit'),
      then: (t) async => t.tap(find.text('Raspored').first),
    ),
  );
  testWidgets(
    'v6 kalendar dan',
    (t) => shot(t, 'v6_kalendar_dan', tab: 'Kalendar', then: (t) async => t.tap(find.byTooltip('Dan po satima'))),
  );
  testWidgets(
    'v6 uspjesi',
    (t) => shot(t, 'v6_uspjesi', size: const Size(390, 1500), home: (_) => const RewardsScreen()),
  );
  testWidgets(
    'v6 postavke',
    (t) => shot(t, 'v6_postavke', size: const Size(390, 2400), home: (_) => const SettingsScreen()),
  );
  testWidgets(
    'v6 widget',
    (t) => shot(t, 'v6_widget', size: const Size(390, 1300), home: (_) => const WidgetSettingsScreen()),
  );
  testWidgets('v6 navike', (t) => shot(t, 'v6_navike', tab: 'Navike'));
  testWidgets('v6 projekti', (t) => shot(t, 'v6_projekti', tab: 'Projekti'));
  testWidgets(
    'v6 detalj',
    (t) => shot(
      t,
      'v6_detalj',
      size: const Size(390, 1500),
      home: (sid) => TaskDetailScreen(projectId: sid, taskId: 's1'),
    ),
  );
  testWidgets('danas', (t) => shot(t, '01_danas'));
  testWidgets('danas tamno', (t) => shot(t, '02_danas_tamno', theme: ThemeMode.dark));
  testWidgets('navike', (t) => shot(t, '03_navike', tab: 'Navike'));
  testWidgets('projekti', (t) => shot(t, '04_projekti', tab: 'Projekti'));
  testWidgets('ciljevi', (t) => shot(t, '05_ciljevi', tab: 'Ciljevi'));
  testWidgets('kalendar', (t) => shot(t, '06_kalendar', tab: 'Kalendar'));
  testWidgets('grupa tabla', (t) => shot(t, '07_grupa', home: (sid) => ProjectScreen(projectId: sid)));
  testWidgets(
    'chat',
    (t) => shot(
      t,
      '08_chat',
      home: (sid) => ProjectScreen(projectId: sid, initialTab: 'chat'),
    ),
  );
  testWidgets('racunar', (t) => shot(t, '09_racunar', size: const Size(1366, 820)));
  testWidgets('ciljevi detalj', (t) => shot(t, '10_ciljevi_ekran', home: (_) => const GoalsScreen()));
  testWidgets('sprint', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2.5;
    t.view.devicePixelRatio = 2.5;
    final h = await Harness.create();
    final sid = await seed(h);
    final sprints = await h.db.collection('spaces').doc(sid).collection('sprints').get();
    await t.pumpWidget(
      h.app(
        home: SprintScreen(projectId: sid, sprintId: sprints.docs.first.id),
      ),
    );
    await settle(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/11_sprint.png'));
    await t.pumpWidget(const SizedBox());
    t.view.reset();
  });
}

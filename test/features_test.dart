import 'package:duha_app/models/task.dart';
import 'package:duha_app/screens/focus_screen.dart';
import 'package:duha_app/services/repository.dart';
import 'package:duha_app/screens/search_screen.dart';
import 'package:duha_app/screens/task_detail_screen.dart';
import 'package:duha_app/ui/check_button.dart';
import 'package:duha_app/screens/project_screen.dart';
import 'package:duha_app/screens/templates_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/harness.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
  await t.pumpAndSettle();
}

Future<void> tall(WidgetTester t) async {
  t.view.physicalSize = const Size(420, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  setUpAll(() => initializeDateFormatting());

  test('pretraga ne gleda velika slova ni kvačice', () {
    expect(SearchScreen.matches('Godišnji izvještaj', 'izvjestaj'), isTrue);
    expect(SearchScreen.matches('Godišnji izvještaj', 'GODIS izv'), isTrue);
    expect(SearchScreen.matches('Godišnji izvještaj', 'sastanak'), isFalse);
    expect(SearchScreen.matches('bilo šta', '   '), isFalse);
  });

  testWidgets('pretraga pronalazi zadatak', (t) async {
    final h = await Harness.create();
    h.repo.createTask(const TaskItem(id: '', projectId: 'p_a', title: 'Kalibracija vage', createdBy: 'a'), 'Amra');
    await t.pumpWidget(h.app(home: const SearchScreen()));
    await settle(t);
    await t.enterText(find.byType(TextField), 'vage');
    await settle(t);
    expect(find.text('Kalibracija vage'), findsOneWidget);
  });

  testWidgets('plan dana: izabrani zadatak ide na vrh ekrana Danas', (t) async {
    await tall(t);
    final h = await Harness.create();
    for (final title in ['Prvi', 'Drugi', 'Treći']) {
      h.repo.createTask(TaskItem(id: '', projectId: 'p_a', title: title, createdBy: 'a'), 'Amra');
    }
    await t.pumpWidget(h.app());
    await settle(t);
    await t.tap(find.text('Isplaniraj'));
    await settle(t);
    await t.tap(find.widgetWithText(CheckboxListTile, 'Drugi'));
    await t.pump();
    await t.tap(find.text('Sačuvaj plan (1)'));
    await settle(t);
    expect(find.text('Moj plan za danas'), findsOneWidget);
    final profile = await h.db.collection('users').doc('a').get();
    expect((profile.data()!['myDay'] as Map)['tasks'], hasLength(1));
  });

  testWidgets('fokus: preskakanje prelazi na pauzu', (t) async {
    final h = await Harness.create();
    await t.pumpWidget(
      h.app(
        home: const FocusScreen(
          task: TaskItem(id: 't', projectId: 'p_a', title: 'Pisanje', createdBy: 'a'),
        ),
      ),
    );
    await settle(t);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Vrijeme za rad'), findsOneWidget);
    await t.tap(find.byTooltip('Preskoči'));
    await settle(t);
    expect(find.text('05:00'), findsOneWidget);
    expect(find.text('Pauza, odmorite se'), findsOneWidget);
  });

  testWidgets('šablon pravi projekat sa svim zadacima', (t) async {
    await tall(t);
    final h = await Harness.create();
    await t.pumpWidget(h.app(home: const TemplatesScreen()));
    await settle(t);
    await t.tap(find.text('Selidba'));
    await settle(t);
    final projects = (await h.db.collection('spaces').where('name', isEqualTo: 'Selidba').get()).docs;
    expect(projects, hasLength(1));
    expect(projects.single.data()['emoji'], '📦');
    final tasks = await h.openTasks(projects.single.id);
    expect(tasks, hasLength(6));
    expect(projects.single.data()['taskCount'], 6);
  });

  testWidgets('chat: reakcija i odgovor na poruku', (t) async {
    await tall(t);
    final h = await Harness.create();
    final sid = await h.repo.createProject(name: 'Tim', uid: 'a', memberName: 'Amra Hodžić');
    final code = (await h.db.collection('spaces').doc(sid).get()).data()!['inviteCode'] as String;
    await h.repo.joinByCode(code, 'b', 'Belma Kovač');
    await h.repo.sendMessage(sid, 'b', 'Belma Kovač', 'Ko nosi uzorke?');
    await t.pumpWidget(
      h.app(
        home: ProjectScreen(projectId: sid, initialTab: 'chat'),
      ),
    );
    await settle(t);
    await t.longPress(find.text('Ko nosi uzorke?'));
    await settle(t);
    await t.tap(find.text('👍'));
    await settle(t);
    var msg = (await h.db.collection('spaces').doc(sid).collection('messages').get()).docs.single.data();
    expect((msg['reactions'] as Map)['👍'], ['a']);

    await t.longPress(find.text('Ko nosi uzorke?'));
    await settle(t);
    await t.tap(find.text('Odgovori'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Ja');
    await t.tap(find.byTooltip('Pošalji'));
    await settle(t);
    final all = (await h.db.collection('spaces').doc(sid).collection('messages').get()).docs;
    msg = all.firstWhere((d) => d.data()['text'] == 'Ja').data();
    expect((msg['replyTo'] as Map)['text'], 'Ko nosi uzorke?');
  });

  testWidgets('poruka s dugmetom "Poništi" nestaje sama', (t) async {
    final h = await Harness.create();
    h.repo.createTask(const TaskItem(id: '', projectId: 'p_a', title: 'Mlijeko', createdBy: 'a'), 'Amra');
    await t.pumpWidget(h.app());
    await settle(t);
    await t.tap(find.byType(CheckButton).first);
    await settle(t);
    expect(find.text('Poništi'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(find.text('Poništi'), findsNothing);
  });

  testWidgets('zakašnjeli zadaci jednim dodirom idu na danas', (t) async {
    await tall(t);
    final h = await Harness.create();
    final old = DateTime.now().subtract(const Duration(days: 3));
    for (final title in ['Stari 1', 'Stari 2']) {
      h.repo.createTask(
        TaskItem(
          id: '',
          projectId: 'p_a',
          title: title,
          createdBy: 'a',
          dueDate: DateTime(old.year, old.month, old.day),
        ),
        'Amra',
      );
    }
    await t.pumpWidget(h.app());
    await settle(t);
    expect(find.text('Kasni'), findsOneWidget);
    await t.tap(find.text('Sve na danas'));
    await settle(t);
    final today = DateTime.now();
    final open = await h.openTasks('p_a');
    expect(open.every((x) => x.dueDate == DateTime(today.year, today.month, today.day)), isTrue);
  });

  testWidgets('podzadatak i stavka iz opisa u detaljima zadatka', (t) async {
    await tall(t);
    final h = await Harness.create();
    final id = h.repo.createTask(
      const TaskItem(id: '', projectId: 'p_a', title: 'Selidba', createdBy: 'a', description: 'Spisak:\n[ ] Kutije'),
      'Amra',
    );
    await t.pumpWidget(
      h.app(
        home: TaskDetailScreen(projectId: 'p_a', taskId: id),
      ),
    );
    await settle(t);
    expect(find.text('Kutije'), findsOneWidget);
    await t.tap(find.text('Kutije'));
    await settle(t);
    expect((await h.task('p_a', id)).description, 'Spisak:\n[x] Kutije');

    await t.tap(find.text('Dodaj podzadatak').last);
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Kuhinja');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    final open = await h.openTasks('p_a');
    final child = open.firstWhere((x) => x.title == 'Kuhinja');
    expect(child.parentId, id);
    expect((await h.task('p_a', id)).subCount, 1);
  });

  testWidgets('projekat: sekcije i grupisanje u listi', (t) async {
    await tall(t);
    final h = await Harness.create();
    final pid = await h.repo.createProject(name: 'Audit', uid: 'a', memberName: 'Amra Hodžić', emoji: '📋');
    final sec = await h.repo.addSection((await h.project(pid))!, 'Priprema');
    h.repo.createTask(
      TaskItem(id: '', projectId: pid, sectionId: sec, title: 'Procedure', createdBy: 'a', priority: 3),
      'Amra',
    );
    h.repo.createTask(TaskItem(id: '', projectId: pid, title: 'Bez sekcije', createdBy: 'a'), 'Amra');
    await t.pumpWidget(h.app(home: ProjectScreen(projectId: pid)));
    await settle(t);
    expect(find.text('Priprema'), findsOneWidget);
    expect(find.text('Procedure'), findsOneWidget);
    expect(find.text('Dodaj sekciju'), findsOneWidget);
    await t.tap(find.text('Po sekciji'));
    await settle(t);
    await t.tap(find.text('Po prioritetu').last);
    await settle(t);
    expect(find.text('Hitno'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

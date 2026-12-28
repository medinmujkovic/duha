import 'package:duha_app/models/task.dart';
import 'package:duha_app/screens/focus_screen.dart';
import 'package:duha_app/screens/search_screen.dart';
import 'package:duha_app/screens/space_screen.dart';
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
    h.repo.createTask(const TaskItem(id: '', spaceId: 'p_a', title: 'Kalibracija vage', createdBy: 'a'), 'Amra');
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
      h.repo.createTask(TaskItem(id: '', spaceId: 'p_a', title: title, createdBy: 'a'), 'Amra');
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
    await t.pumpWidget(h.app(
        home: const FocusScreen(task: TaskItem(id: 't', spaceId: 'p_a', title: 'Pisanje', createdBy: 'a'))));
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
    final projects = await h.db.collection('spaces').doc('p_a').collection('projects').get();
    expect(projects.docs.single.data()['name'], 'Selidba');
    final tasks = await h.openTasks('p_a');
    expect(tasks, hasLength(6));
    expect(tasks.every((x) => x.projectId == projects.docs.single.id), isTrue);
  });

  testWidgets('chat: reakcija i odgovor na poruku', (t) async {
    await tall(t);
    final h = await Harness.create();
    final sid = await h.repo.createGroup('Tim', 'a', 'Amra Hodžić');
    final code = (await h.db.collection('spaces').doc(sid).get()).data()!['inviteCode'] as String;
    await h.repo.joinByCode(code, 'b', 'Belma Kovač');
    await h.repo.sendMessage(sid, 'b', 'Belma Kovač', 'Ko nosi uzorke?');
    await t.pumpWidget(h.app(home: SpaceScreen(spaceId: sid, initialTab: 'chat')));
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
}

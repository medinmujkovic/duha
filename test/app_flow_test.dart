import 'package:duha_app/models/task.dart';
import 'package:duha_app/services/app_data.dart';
import 'package:duha_app/ui/check_button.dart';
import 'package:duha_app/models/habit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/harness.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  testWidgets('brzi unos pravi zadatak, kvačica ga završava', (t) async {
    await tall(t);
    final h = await Harness.create();
    await t.pumpWidget(h.app());
    await settle(t);
    expect(find.textContaining('Amra'), findsWidgets);

    await t.tap(find.byTooltip('Novi zadatak'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Kupiti mlijeko #kuća !visok');
    await t.pump();
    expect(find.text('kuća'), findsOneWidget);
    expect(find.text('Visok'), findsOneWidget);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);

    expect(find.text('Kupiti mlijeko'), findsOneWidget);
    final open = await h.openTasks('p_a');
    expect(open.single.priority, 2);
    expect(open.single.tags, ['kuća']);

    await t.tap(find.byType(CheckButton).first);
    await settle(t);
    expect(await h.openTasks('p_a'), isEmpty);
    expect(find.textContaining('Sve je urađeno'), findsOneWidget);
  });

  testWidgets('zajednički zadatak: moj dio ide u "Čeka druge", pa se zadatak zatvara', (t) async {
    await tall(t);
    final h = await Harness.create();
    final sid = await h.repo.createProject(name: 'Laboratorij', uid: 'a', memberName: 'Amra Hodžić');
    final code = (await h.db.collection('spaces').doc(sid).get()).data()!['inviteCode'] as String;
    await h.repo.joinByCode(code, 'b', 'Belma Kovač');
    h.repo.createTask(
      const TaskItem(
        id: 't1',
        projectId: '',
        title: 'Godišnji izvještaj',
        createdBy: 'a',
        type: TaskType.shared,
        assigneeIds: ['a', 'b'],
        parts: {'a': TaskPart(), 'b': TaskPart()},
      ).copyWithSpace(sid),
      'Amra',
    );
    await t.pumpWidget(h.app());
    await settle(t);
    expect(find.text('Godišnji izvještaj'), findsOneWidget);
    expect(find.textContaining('0/2', findRichText: true), findsOneWidget);

    await t.tap(find.byType(CheckButton).first);
    await settle(t);
    expect(find.text('Čeka druge'), findsOneWidget);
    expect(find.textContaining('1/2', findRichText: true), findsOneWidget);
    final task = await h.task(sid, 't1');
    h.repo.toggle(task, 'b', 'Belma Kovač', true);
    await settle(t);
    final done = await h.task(sid, 't1');
    expect(done.isDone, isTrue);
    expect(find.text('Godišnji izvještaj'), findsNothing);
  });

  testWidgets('svi glavni ekrani se otvaraju na telefonu i računaru, svijetlo i tamno', (t) async {
    for (final size in [const Size(390, 844), const Size(1280, 800)]) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        await t.binding.setSurfaceSize(size);
        final h = await Harness.create(lang: theme == ThemeMode.dark ? 'en' : 'bs', theme: theme);
        final pid = await h.repo.createProject(name: 'Akreditacija', uid: 'a', memberName: 'Amra Hodžić');
        await h.repo.addSection((await h.project(pid))!, 'Priprema');
        await t.pumpWidget(h.app());
        await settle(t);
        final labels = theme == ThemeMode.dark
            ? ['Calendar', 'Habits', 'Projects', 'Goals', 'Today']
            : ['Kalendar', 'Navike', 'Projekti', 'Ciljevi', 'Danas'];
        for (final l in labels) {
          await t.tap(find.text(l).last);
          await settle(t);
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox());
        await t.pump();
      }
    }
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('navika se pravi i označava', (t) async {
    await tall(t);
    final h = await Harness.create();
    await t.pumpWidget(h.app());
    await settle(t);
    await t.tap(find.text('Navike').last);
    await settle(t);
    await t.tap(find.byTooltip('Nova navika'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Čitanje 20 minuta');
    await t.tap(find.text('Učenje'));
    await t.ensureVisible(find.text('Sačuvaj'));
    await t.tap(find.text('Sačuvaj'));
    await settle(t);
    expect(find.text('Čitanje 20 minuta'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Čitanje 20 minuta'));
    await settle(t);
    final habit = (await h.habits('p_a')).single;
    expect(habit.log, hasLength(1));
    expect(habit.category, HabitCategory.learning);
  });

  testWidgets('chat grupe šalje poruku sa spominjanjem', (t) async {
    await tall(t);
    final h = await Harness.create();
    final sid = await h.repo.createProject(name: 'Tim', uid: 'a', memberName: 'Amra Hodžić');
    final code = (await h.db.collection('spaces').doc(sid).get()).data()!['inviteCode'] as String;
    await h.repo.joinByCode(code, 'b', 'Belma Kovač');
    await t.pumpWidget(h.app());
    await settle(t);
    await t.tap(find.text('Projekti').last);
    await settle(t);
    await t.tap(find.text('Tim'));
    await settle(t);
    await t.tap(find.text('Chat'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Zdravo @belma, pogledaj izvještaj');
    await t.tap(find.byTooltip('Pošalji'));
    await settle(t);
    expect(find.text('Zdravo @belma, pogledaj izvještaj'), findsOneWidget);
    final acts = await h.activity(sid);
    expect(acts.any((a) => a.targetIds.contains('b')), isTrue);
  });
}

extension on TaskItem {
  TaskItem copyWithSpace(String projectId) => TaskItem.fromMap(projectId, id, toMap());
}

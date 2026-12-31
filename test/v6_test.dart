import 'package:duha_app/models/task.dart';
import 'package:duha_app/screens/calendar_screen.dart';
import 'package:duha_app/screens/rewards_screen.dart';
import 'package:duha_app/screens/settings_screen.dart';
import 'package:duha_app/screens/today_screen.dart';
import 'package:duha_app/screens/widget_settings_screen.dart';
import 'package:duha_app/services/repository.dart';
import 'package:duha_app/ui/quick_add.dart';
import 'package:duha_app/ui/schedule_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/harness.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  testWidgets('brzi unos: prepoznato se vidi odvojeno od naslova, X ga vraća u naslov', (t) async {
    await tall(t);
    final h = await Harness.create();
    await t.pumpWidget(
      h.app(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(onPressed: () => showQuickAdd(c), child: const Text('otvori')),
          ),
        ),
      ),
    );
    await t.tap(find.text('otvori'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Pregled sutra #lab');
    await t.pump();
    expect(find.text('Naslov: Pregled', findRichText: true), findsOneWidget); // naslov ispod polja
    expect(find.text('lab'), findsOneWidget); // oznaka kao posebna postavka
    // Datum se vraća u naslov.
    await t.tap(find.byTooltip('Ostavi u naslovu').first);
    await t.pump();
    expect(find.text('Naslov: Pregled sutra', findRichText: true), findsOneWidget);
    await t.tap(find.byTooltip('Sačuvaj'));
    await settle(t);
    final task = (await h.openTasks('p_a')).single;
    expect(task.title, 'Pregled sutra');
    expect(task.dueDate, isNull);
    expect(task.tags, ['lab']);
  });

  testWidgets('raspored u jednom prozoru: datum, vrijeme i trajanje odjednom', (t) async {
    await tall(t);
    final h = await Harness.create();
    Schedule? result;
    await t.pumpWidget(
      h.app(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showScheduleSheet(c, Schedule.none),
              child: const Text('otvori'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('otvori'));
    await settle(t);
    await t.tap(find.text('Sutra'));
    await t.pump();
    await t.tap(find.text('09:00'));
    await t.pump();
    await t.ensureVisible(find.text('1 h'));
    await t.tap(find.text('1 h'));
    await t.pump();
    await t.ensureVisible(find.text('Gotovo'));
    await t.tap(find.text('Gotovo'));
    await settle(t);
    final now = DateTime.now();
    expect(result!.due, DateTime(now.year, now.month, now.day + 1, 9));
    expect(result!.hasTime, isTrue);
    expect(result!.end, DateTime(now.year, now.month, now.day + 1, 10));
    expect(result!.reminders, [0]);
  });

  testWidgets('ekran Danas: sakriven dio se ne prikazuje', (t) async {
    await tall(t);
    final h = await Harness.create();
    h.repo.createTask(
      TaskItem(id: '', projectId: 'p_a', title: 'Danasnji', createdBy: 'a', dueDate: DateTime.now()),
      'A',
    );
    await t.pumpWidget(h.app(home: const TodayScreen()));
    await settle(t);
    expect(find.text('Danasnji'), findsOneWidget);
    await h.settings.setTodayLayout(h.settings.todayOrder, {'today'});
    await settle(t);
    expect(find.text('Danasnji'), findsNothing);
  });

  testWidgets('kalendar: dan po satima prikazuje termin na njegovom satu', (t) async {
    await tall(t);
    final h = await Harness.create();
    final now = DateTime.now();
    h.repo.createTask(
      TaskItem(
        id: '',
        projectId: 'p_a',
        title: 'Sastanak',
        createdBy: 'a',
        dueDate: DateTime(now.year, now.month, now.day, 14),
        hasDueTime: true,
        endDate: DateTime(now.year, now.month, now.day, 15, 30),
      ),
      'A',
    );
    await t.pumpWidget(h.app(home: const CalendarScreen()));
    await settle(t);
    await t.tap(find.byTooltip('Dan po satima'));
    await settle(t);
    expect(find.text('Sastanak'), findsOneWidget);
    expect(find.text('14:00–15:30'), findsOneWidget);
  });

  testWidgets('uspjesi, postavke i widget se otvaraju bez grešaka', (t) async {
    await tall(t);
    final h = await Harness.create();
    for (final screen in const [RewardsScreen(), SettingsScreen(), WidgetSettingsScreen()]) {
      await t.pumpWidget(h.app(home: screen));
      await settle(t);
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(h.app(home: const LegalScreen(privacy: true)));
    await settle(t);
    expect(find.text('Politika privatnosti'), findsOneWidget);
  });
}

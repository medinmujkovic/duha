import 'package:material_ui/material_ui.dart';
import 'package:duha_app/screens/calendar_screen.dart';
import 'package:duha_app/ui/day_arc.dart';
import 'package:duha_app/ui/helpers.dart';
import 'package:duha_app/ui/palette.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/harness.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async => initializeDateFormatting());

  test('sunce na luku dana i izbor teme boja', () {
    final d = DateTime(2026, 12, 28);
    expect(DayHeader.dayFraction(d.add(const Duration(hours: 5))), 0);
    expect(DayHeader.dayFraction(d.add(const Duration(hours: 13, minutes: 30))), closeTo(0.5, 1e-9));
    expect(DayHeader.dayFraction(d.add(const Duration(hours: 22))), 1);
    expect(DuhaPalette.byId('ponoc').id, 'ponoc');
    expect(DuhaPalette.byId('nepoznata').id, 'tirkiz');
    expect(DuhaPalette.all.map((p) => p.id).toSet(), hasLength(4));
  });

  testWidgets('tema boja se čuva u postavkama', (t) async {
    final h = await Harness.create();
    expect(h.settings.palette.id, 'tirkiz');
    await h.settings.setPalette(DuhaPalette.zora);
    final again = await Harness.create(palette: h.settings.palette.id);
    expect(again.settings.palette.id, 'zora');
  });

  test('greške prijave imaju jasnu poruku na oba jezika', () {
    for (final lang in ['bs', 'en']) {
      for (final code in [
        'email-already-in-use',
        'weak-password',
        'invalid-credential',
        'app-not-authorized',
      ]) {
        final msg = friendlyError(lang, FirebaseAuthException(code: code, message: 'raw'));
        expect(msg.contains('raw'), isFalse, reason: '$lang $code');
        expect(msg, isNotEmpty);
      }
    }
    expect(friendlyError('bs', FirebaseAuthException(code: 'nesto-novo', message: 'raw')), contains('raw'));
  });

  testWidgets('kalendar: sedmica, pa cijeli mjesec, lista ispod', (t) async {
    t.view.physicalSize = const Size(420, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final h = await Harness.create();
    await t.pumpWidget(h.app(home: const CalendarScreen()));
    await settle(t);
    // Sklopljeno: jedan red od 7 dana.
    expect(find.byTooltip('Prikaži cijeli mjesec'), findsOneWidget);
    expect(find.text('Danas'), findsWidgets);
    await t.tap(find.byTooltip('Prikaži cijeli mjesec'));
    await settle(t);
    expect(find.byTooltip('Prikaži sedmicu'), findsOneWidget);
    // Cijeli mjesec sadrži i 15. dan bilo kojeg mjeseca.
    expect(find.text('15'), findsOneWidget);
  });
}

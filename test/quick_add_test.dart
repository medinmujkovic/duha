import 'package:duha_app/logic/quick_add_parser.dart';
import 'package:duha_app/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Četvrtak, 10. decembar 2026, 12:00
  final now = DateTime(2026, 12, 10, 12);
  QuickAddResult p(String s) => QuickAddParser.parse(s, now);

  test('sutra s vremenom, oznakom i prioritetom', () {
    final r = p('sutra 9h prezentacija #posao !visok');
    expect(r.title, 'prezentacija');
    expect(r.due, DateTime(2026, 12, 11, 9));
    expect(r.hasTime, isTrue);
    expect(r.tags, ['posao']);
    expect(r.priority, 2);
  });

  test('dan u sedmici i vrijeme sa minutama', () {
    final r = p('Sastanak tima u petak u 14:30');
    expect(r.title, 'Sastanak tima');
    expect(r.due, DateTime(2026, 12, 11, 14, 30));
  });

  test('isti dan u sedmici znači sljedeću sedmicu', () {
    expect(p('četvrtak izvještaj').due, DateTime(2026, 12, 17));
  });

  test('engleski', () {
    final r = p('Call mom tomorrow at 6pm !urgent');
    expect(r.title, 'Call mom');
    expect(r.due, DateTime(2026, 12, 11, 18));
    expect(r.priority, 3);
  });

  test('tačan datum bez godine prelazi u sljedeću godinu ako je prošao', () {
    expect(p('Rođendan 3.1.').due, DateTime(2027, 1, 3));
    expect(p('Predaja 20.12.2026').due, DateTime(2026, 12, 20));
  });

  test('samo vrijeme koje je prošlo znači sutra', () {
    final r = p('Trening 8:00');
    expect(r.due, DateTime(2026, 12, 11, 8));
  });

  test('ponavljanje bez datuma počinje danas', () {
    final r = p('Popiti vitamine svaki dan');
    expect(r.title, 'Popiti vitamine');
    expect(r.recurrence, Recurrence.daily);
    expect(r.due, DateTime(2026, 12, 10));
  });

  test('za N dana i spominjanje člana', () {
    final r = p('Pregledati SOP za 3 dana @Amra');
    expect(r.title, 'Pregledati SOP');
    expect(r.due, DateTime(2026, 12, 13));
    expect(r.mentions, ['Amra']);
  });

  test('običan tekst ostaje netaknut', () {
    final r = p('Kupiti mlijeko');
    expect(r.title, 'Kupiti mlijeko');
    expect(r.hasExtras, isFalse);
  });

  test('prepoznaje spomenute članove', () {
    final ids = QuickAddParser.mentionedIds('Hej @amra i @MirsadH, pogledajte', {
      'u1': 'Amra Kovač',
      'u2': 'Mirsad H',
      'u3': 'Ena',
    });
    expect(ids, unorderedEquals(['u1', 'u2']));
  });

  group('Napredno ponavljanje', () {
    final mon = DateTime(2026, 12, 28, 8); // ponedjeljak
    test('radni dani', () {
      final r = QuickAddParser.parse('stand-up svaki radni dan 9h', mon);
      expect(r.recurrence, Recurrence.weekdays);
      expect(r.title, 'stand-up');
    });
    test('svakih N dana', () {
      final r = QuickAddParser.parse('zaliti cvijeće svakih 3 dana', mon);
      expect(r.recurrence, Recurrence.interval);
      expect(r.repeatEvery, 3);
      expect(r.title, 'zaliti cvijeće');
      expect(QuickAddParser.parse('water plants every 4 days', mon).repeatEvery, 4);
    });
    test('izabrani dani i prvi termin', () {
      final r = QuickAddParser.parse('trening svake srijede i petka', mon);
      expect(r.recurrence, Recurrence.days);
      expect(r.repeatDays, [3, 5]);
      expect(r.due, DateTime(2026, 12, 30));
      expect(r.title, 'trening');
      expect(QuickAddParser.parse('gym every monday and thursday', mon).repeatDays, [1, 4]);
    });
    test('"svaki dan" i dalje radi', () {
      expect(QuickAddParser.parse('čitanje svaki dan', mon).recurrence, Recurrence.daily);
    });
  });

  group('prepoznati dijelovi', () {
    final now = DateTime(2026, 6, 3, 10); // srijeda

    test('pozicije prepoznatih dijelova odgovaraju unosu', () {
      const input = 'sutra 9h prezentacija #posao !visok';
      final r = QuickAddParser.parse(input, now);
      expect(r.title, 'prezentacija');
      final texts = [for (final s in r.spans) input.substring(s.start, s.end)];
      expect(texts, ['sutra', '9h', '#posao', '!visok']);
      expect(r.spans.map((s) => s.kind), [QuickToken.date, QuickToken.time, QuickToken.tag, QuickToken.priority]);
    });

    test('zanemareni dio ostaje u naslovu', () {
      final r = QuickAddParser.parse('kupiti mlijeko sutra', now, ignore: {'sutra'});
      expect(r.title, 'kupiti mlijeko sutra');
      expect(r.due, isNull);
      expect(r.spans, isEmpty);
    });

    test('neispravan datum se ne briše iz naslova', () {
      final r = QuickAddParser.parse('soba 32.13.', now);
      expect(r.due, isNull);
      expect(r.title, 'soba 32.13.');
    });
  });
}

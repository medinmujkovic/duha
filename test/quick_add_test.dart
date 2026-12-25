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
    final ids = QuickAddParser.mentionedIds(
        'Hej @amra i @MirsadH, pogledajte', {'u1': 'Amra Kovač', 'u2': 'Mirsad H', 'u3': 'Ena'});
    expect(ids, unorderedEquals(['u1', 'u2']));
  });
}

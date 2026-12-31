import '../models/task.dart';

/// Vrsta prepoznatog dijela teksta.
enum QuickToken { date, time, repeat, priority, tag, mention }

/// Prepoznati dio teksta: položaj u unosu i vrsta.
class QuickAddSpan {
  const QuickAddSpan(this.start, this.end, this.kind, this.text);

  final int start;
  final int end;
  final QuickToken kind;
  final String text;

  /// Ključ za "ne prepoznaj ovo": isti tekst se poslije ostavlja u naslovu.
  String get key => text.trim().toLowerCase();
}

/// Rezultat brzog unosa, npr. "sutra 9h prezentacija #posao !visok".
class QuickAddResult {
  final String title;
  final DateTime? due;
  final bool hasTime;
  final int? priority;
  final List<String> tags;
  final List<String> mentions;
  final Recurrence recurrence;
  final int repeatEvery;
  final List<int> repeatDays;

  /// Dijelovi unosa koji su prepoznati (ne ulaze u naslov).
  final List<QuickAddSpan> spans;

  const QuickAddResult({
    required this.title,
    this.due,
    this.hasTime = false,
    this.priority,
    this.tags = const [],
    this.mentions = const [],
    this.recurrence = Recurrence.none,
    this.repeatEvery = 1,
    this.repeatDays = const [],
    this.spans = const [],
  });

  bool get hasExtras =>
      due != null || priority != null || tags.isNotEmpty || mentions.isNotEmpty || recurrence != Recurrence.none;
}

/// Prepoznaje datum, vrijeme, prioritet, oznake i ponavljanje u jednoj
/// rečenici, na bosanskom i engleskom. Prepoznati dijelovi se uklanjaju iz
/// naslova.
class QuickAddParser {
  QuickAddParser._();

  static const _end = r'(?=$|\s|[,.;!?])';
  static const _start = r'(?<=^|\s)';

  static RegExp _w(String body) => RegExp('$_start(?:$body)$_end', caseSensitive: false, unicode: true);

  static const _weekdays = <String, int>{
    'ponedjeljak': 1,
    'ponedeljak': 1,
    'monday': 1,
    'utorak': 2,
    'tuesday': 2,
    'srijeda': 3,
    'srijedu': 3,
    'wednesday': 3,
    'četvrtak': 4,
    'cetvrtak': 4,
    'thursday': 4,
    'petak': 5,
    'friday': 5,
    'subota': 6,
    'subotu': 6,
    'saturday': 6,
    'nedjelja': 7,
    'nedjelju': 7,
    'sunday': 7,
  };

  /// [ignore] su ključevi dijelova koje korisnik želi zadržati u naslovu.
  static QuickAddResult parse(String input, DateTime now, {Set<String> ignore = const {}}) {
    // Razmak na početku i kraju olakšava granice riječi; pozicije u [text]
    // su za jedan veće nego u [input].
    var text = ' $input ';
    final spans = <QuickAddSpan>[];
    QuickToken kind = QuickToken.date;
    final today = DateTime(now.year, now.month, now.day);
    DateTime? date;
    int? hour;
    int minute = 0;
    int? priority;
    var recurrence = Recurrence.none;
    var repeatEvery = 1;
    final repeatDays = <int>{};
    final tags = <String>[];
    final mentions = <String>[];

    // Prepoznati dio se zamijeni razmacima iste dužine, pa pozicije ostalih
    // dijelova ostaju tačne.
    String cut(RegExp re, void Function(RegExpMatch m) onMatch, {bool once = true}) {
      final matches = re.allMatches(text).where((m) => !ignore.contains(m.group(0)!.trim().toLowerCase())).toList();
      if (matches.isEmpty) return text;
      final use = once ? [matches.first] : matches;
      for (final m in use) {
        final before = (date, hour, priority, recurrence, tags.length, mentions.length, repeatDays.length);
        onMatch(m);
        final after = (date, hour, priority, recurrence, tags.length, mentions.length, repeatDays.length);
        if (before == after) continue;
        spans.add(QuickAddSpan(m.start - 1, m.end - 1, kind, m.group(0)!));
      }
      for (final m in use.reversed) {
        if (spans.any((s) => s.start == m.start - 1)) {
          text = text.replaceRange(m.start, m.end, ' ' * (m.end - m.start));
        }
      }
      return text;
    }

    kind = QuickToken.repeat;
    // Ponavljanje (prvo duži izrazi, da "svaki radni dan" ne postane "svaki dan")
    cut(
      _w(r'svaki radni dan|svakog radnog dana|radnim danima|every weekday|weekdays'),
      (_) => recurrence = Recurrence.weekdays,
    );
    cut(_w(r'(?:svakih|every)\s+(\d{1,2})\s+(?:dana|days)'), (m) {
      final n = int.parse(m.group(1)!);
      if (n >= 2) {
        recurrence = Recurrence.interval;
        repeatEvery = n;
      }
    });
    if (recurrence == Recurrence.none) {
      // "svake srijede i petka", "every monday and thursday"
      const names = {
        'ponedjeljka': 1,
        'ponedeljka': 1,
        'monday': 1,
        'mondays': 1,
        'utorka': 2,
        'tuesday': 2,
        'tuesdays': 2,
        'srijede': 3,
        'wednesday': 3,
        'wednesdays': 3,
        'četvrtka': 4,
        'cetvrtka': 4,
        'thursday': 4,
        'thursdays': 4,
        'petka': 5,
        'friday': 5,
        'fridays': 5,
        'subote': 6,
        'saturday': 6,
        'saturdays': 6,
        'nedjelje': 7,
        'sunday': 7,
        'sundays': 7,
      };
      final day = names.keys.join('|');
      cut(_w('(?:svakog|svake|every)\\s+($day)(?:\\s*(?:,|i|and)\\s*($day))*'), (m) {
        for (final w in RegExp(day, caseSensitive: false).allMatches(m.group(0)!.toLowerCase())) {
          repeatDays.add(names[w.group(0)!]!);
        }
        recurrence = Recurrence.days;
      });
    }
    cut(_w(r'svaki dan|svakog dana|svakodnevno|every day|everyday|daily'), (_) => recurrence = Recurrence.daily);
    cut(_w(r'svake sedmice|svaku sedmicu|sedmično|sedmicno|every week|weekly'), (_) => recurrence = Recurrence.weekly);
    cut(
      _w(r'svakog mjeseca|svaki mjesec|mjesečno|mjesecno|every month|monthly'),
      (_) => recurrence = Recurrence.monthly,
    );

    // Oznake i spominjanja
    kind = QuickToken.tag;
    cut(RegExp(r'(?<=^|\s)#([\p{L}\p{N}_\-]+)', unicode: true), (m) => tags.add(m.group(1)!), once: false);
    kind = QuickToken.mention;
    cut(RegExp(r'(?<=^|\s)@([\p{L}\p{N}_\-.]+)', unicode: true), (m) => mentions.add(m.group(1)!), once: false);

    // Prioritet
    kind = QuickToken.priority;
    final prio = <RegExp, int>{
      _w(r'!(?:hitno|urgent|1)|!!!'): 3,
      _w(r'!(?:visok|visoko|high|2)|!!'): 2,
      _w(r'!(?:srednji|srednje|medium|3)'): 1,
      _w(r'!(?:nizak|nisko|low|4)'): 0,
    };
    for (final e in prio.entries) {
      if (priority != null) break;
      cut(e.key, (_) => priority = e.value);
    }

    // Relativni datumi
    kind = QuickToken.date;
    cut(_w(r'(?:za|in)\s+(\d{1,3})\s+(?:dan|dana|day|days)'), (m) {
      date = today.add(Duration(days: int.parse(m.group(1)!)));
    });
    cut(_w(r'(?:za|in)\s+(\d{1,2})\s+(?:sedmicu|sedmice|sedmica|week|weeks)'), (m) {
      date = today.add(Duration(days: 7 * int.parse(m.group(1)!)));
    });
    if (date == null) {
      cut(_w(r'prekosutra|day after tomorrow'), (_) => date = today.add(const Duration(days: 2)));
    }
    if (date == null) cut(_w(r'sutra|tomorrow'), (_) => date = today.add(const Duration(days: 1)));
    if (date == null) cut(_w(r'danas|today'), (_) => date = today);
    if (date == null) {
      cut(_w(r'večeras|veceras|tonight'), (_) {
        date = today;
        hour ??= 20;
      });
    }

    // Dan u sedmici, npr. "u petak", "next friday"
    if (date == null) {
      final names = _weekdays.keys.join('|');
      cut(_w('(?:(?:u|na|on|next|sljedeći|sljedeći|iduć[ie]|idući)\\s+)?($names)'), (m) {
        final wd = _weekdays[m.group(1)!.toLowerCase()]!;
        var diff = (wd - today.weekday) % 7;
        if (diff == 0) diff = 7;
        date = today.add(Duration(days: diff));
      });
    }

    // Tačan datum: 25.12. ili 25.12.2026 ili 25/12
    if (date == null) {
      cut(RegExp(r'(?<=^|\s)(\d{1,2})[./](\d{1,2})(?:[./](\d{4}))?\.?(?=$|\s|[,;!?])'), (m) {
        final d = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        if (d < 1 || d > 31 || mo < 1 || mo > 12) return;
        var y = m.group(3) == null ? today.year : int.parse(m.group(3)!);
        var candidate = DateTime(y, mo, d);
        if (m.group(3) == null && candidate.isBefore(today)) {
          y += 1;
          candidate = DateTime(y, mo, d);
        }
        date = candidate;
      });
    }

    // Vrijeme: 9h, 9:30, 17h30, u 9, at 9, 9am, 9 pm
    void setTime(int h, int min, String? ampm) {
      var hh = h;
      final ap = ampm?.toLowerCase();
      if (ap == 'pm' && hh < 12) hh += 12;
      if (ap == 'am' && hh == 12) hh = 0;
      if (hh > 23 || min > 59) return;
      hour = hh;
      minute = min;
    }

    kind = QuickToken.time;
    final timePatterns = [
      _w(r'(?:u|at)\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm|h|sati|sata)?'),
      _w(r'(\d{1,2}):(\d{2})\s*(am|pm|h)?'),
      _w(r'(\d{1,2})h(\d{2})?'),
      _w(r'(\d{1,2})\s?(am|pm)'),
    ];
    for (var i = 0; i < timePatterns.length && hour == null; i++) {
      cut(timePatterns[i], (m) {
        final h = int.parse(m.group(1)!);
        switch (i) {
          case 0:
            final g3 = m.group(3)?.toLowerCase();
            setTime(h, int.tryParse(m.group(2) ?? '') ?? 0, g3 == 'am' || g3 == 'pm' ? g3 : null);
          case 1:
            setTime(h, int.parse(m.group(2)!), m.group(3));
          case 2:
            setTime(h, int.tryParse(m.group(2) ?? '') ?? 0, null);
          default:
            setTime(h, 0, m.group(2));
        }
      });
    }

    var hasTime = false;
    DateTime? due = date;
    if (hour != null) {
      hasTime = true;
      final base = due ?? today;
      due = DateTime(base.year, base.month, base.day, hour!, minute);
      // Samo vrijeme, bez datuma: ako je prošlo, znači sutra.
      if (date == null && due.isBefore(now)) due = due.add(const Duration(days: 1));
    }
    if (due == null && recurrence == Recurrence.days && repeatDays.isNotEmpty) {
      var d = today;
      while (!repeatDays.contains(d.weekday)) {
        d = d.add(const Duration(days: 1));
      }
      due = d;
    }
    if (due == null && recurrence == Recurrence.weekdays && today.weekday > DateTime.friday) {
      due = today.add(Duration(days: 8 - today.weekday));
    }
    if (due == null && recurrence != Recurrence.none) due = today;

    var title = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Ostatak veznika na kraju ili početku ("prezentacija u" nakon uklanjanja).
    title = title.replaceAll(RegExp(r'^(?:u|at|on|na)\s+|\s+(?:u|at|on|na)$', caseSensitive: false), '').trim();
    if (title.isEmpty) title = input.trim();

    return QuickAddResult(
      title: title,
      due: due,
      hasTime: hasTime,
      priority: priority,
      tags: tags,
      mentions: mentions,
      recurrence: recurrence,
      repeatEvery: repeatEvery,
      repeatDays: repeatDays.toList()..sort(),
      spans: spans..sort((a, b) => a.start.compareTo(b.start)),
    );
  }

  /// Pronalazi članove spomenute u tekstu (@Ime ili @ImePrezime).
  static List<String> mentionedIds(String text, Map<String, String> memberNames) {
    final lower = text.toLowerCase();
    final out = <String>[];
    memberNames.forEach((uid, name) {
      final parts = name.trim().toLowerCase().split(RegExp(r'\s+'));
      if (parts.isEmpty || parts.first.isEmpty) return;
      final handles = {parts.first, parts.join(), parts.join('.'), parts.join('_')};
      for (final h in handles) {
        if (RegExp('@${RegExp.escape(h)}(?![\\p{L}\\p{N}])', unicode: true).hasMatch(lower)) {
          out.add(uid);
          return;
        }
      }
    });
    return out;
  }
}

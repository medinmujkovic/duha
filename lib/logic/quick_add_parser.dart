import '../models/task.dart';

/// Rezultat brzog unosa, npr. "sutra 9h prezentacija #posao !visok".
class QuickAddResult {
  final String title;
  final DateTime? due;
  final bool hasTime;
  final int? priority;
  final List<String> tags;
  final List<String> mentions;
  final Recurrence recurrence;

  const QuickAddResult({
    required this.title,
    this.due,
    this.hasTime = false,
    this.priority,
    this.tags = const [],
    this.mentions = const [],
    this.recurrence = Recurrence.none,
  });

  bool get hasExtras =>
      due != null || priority != null || tags.isNotEmpty || mentions.isNotEmpty ||
      recurrence != Recurrence.none;
}

/// Prepoznaje datum, vrijeme, prioritet, oznake i ponavljanje u jednoj
/// rečenici, na bosanskom i engleskom. Prepoznati dijelovi se uklanjaju iz
/// naslova.
class QuickAddParser {
  QuickAddParser._();

  static const _end = r'(?=$|\s|[,.;!?])';
  static const _start = r'(?<=^|\s)';

  static RegExp _w(String body) =>
      RegExp('$_start(?:$body)$_end', caseSensitive: false, unicode: true);

  static const _weekdays = <String, int>{
    'ponedjeljak': 1, 'ponedeljak': 1, 'monday': 1,
    'utorak': 2, 'tuesday': 2,
    'srijeda': 3, 'srijedu': 3, 'wednesday': 3,
    'četvrtak': 4, 'cetvrtak': 4, 'thursday': 4,
    'petak': 5, 'friday': 5,
    'subota': 6, 'subotu': 6, 'saturday': 6,
    'nedjelja': 7, 'nedjelju': 7, 'sunday': 7,
  };

  static QuickAddResult parse(String input, DateTime now) {
    var text = ' ${input.trim()} ';
    final today = DateTime(now.year, now.month, now.day);
    DateTime? date;
    int? hour;
    int minute = 0;
    int? priority;
    var recurrence = Recurrence.none;
    final tags = <String>[];
    final mentions = <String>[];

    String cut(RegExp re, void Function(RegExpMatch m) onMatch, {bool once = true}) {
      final matches = re.allMatches(text).toList();
      if (matches.isEmpty) return text;
      final use = once ? [matches.first] : matches;
      for (final m in use) {
        onMatch(m);
      }
      for (final m in use.reversed) {
        text = text.replaceRange(m.start, m.end, ' ');
      }
      return text;
    }

    // Ponavljanje
    cut(_w(r'svaki dan|svakog dana|svakodnevno|every day|everyday|daily'),
        (_) => recurrence = Recurrence.daily);
    cut(_w(r'svake sedmice|svaku sedmicu|sedmično|sedmicno|every week|weekly'),
        (_) => recurrence = Recurrence.weekly);
    cut(_w(r'svakog mjeseca|svaki mjesec|mjesečno|mjesecno|every month|monthly'),
        (_) => recurrence = Recurrence.monthly);

    // Oznake i spominjanja
    cut(RegExp(r'(?<=^|\s)#([\p{L}\p{N}_\-]+)', unicode: true),
        (m) => tags.add(m.group(1)!), once: false);
    cut(RegExp(r'(?<=^|\s)@([\p{L}\p{N}_\-.]+)', unicode: true),
        (m) => mentions.add(m.group(1)!), once: false);

    // Prioritet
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
            setTime(h, int.tryParse(m.group(2) ?? '') ?? 0,
                g3 == 'am' || g3 == 'pm' ? g3 : null);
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

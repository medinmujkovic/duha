import '../models/task.dart';

/// Nagrade za rad: bodovi, nivoi, dnevni cilj s nizom i dostignuća.
///
/// Sve se računa iz brojača na profilu korisnika (`users/{uid}.score`):
/// bodovi, broj završenih zadataka i broj završenih stvari po danu. Brojači se
/// mijenjaju samo povećanjem ili smanjenjem, u istom upisu kao i sam zadatak.
class Rewards {
  Rewards._();

  /// Bodovi za završen zadatak: više za viši prioritet i za podzadatke manje.
  static int pointsFor(TaskItem t) {
    final base = 10 + 5 * t.priority.clamp(0, 3);
    return t.parentId == null ? base : (base / 2).round();
  }

  static const habitPoints = 5;
  static const focusPointsPer25 = 5;

  /// Ukupno bodova potrebno za nivo [level] (nivo 1 od 0 bodova).
  static int pointsForLevel(int level) => 50 * (level - 1) * level;

  static int levelOf(int points) {
    var l = 1;
    while (pointsForLevel(l + 1) <= points) {
      l++;
    }
    return l;
  }

  /// Napredak unutar trenutnog nivoa (0..1).
  static double levelProgress(int points) {
    final l = levelOf(points);
    final from = pointsForLevel(l), to = pointsForLevel(l + 1);
    return ((points - from) / (to - from)).clamp(0, 1).toDouble();
  }

  /// Naziv nivoa (ključ prevoda).
  static String titleKey(int level) => switch (level) {
    <= 2 => 'lvlStarter',
    <= 4 => 'lvlMover',
    <= 7 => 'lvlSteady',
    <= 11 => 'lvlFocused',
    <= 16 => 'lvlMaster',
    _ => 'lvlLegend',
  };

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  /// Niz dana zaredom u kojima je ispunjen dnevni cilj. Današnji dan se
  /// broji ako je cilj već ispunjen, a ne prekida niz ako još nije.
  static int goalStreak(Map<String, int> days, int goal, DateTime now) {
    var d = DateTime(now.year, now.month, now.day);
    if ((days[dayKey(d)] ?? 0) < goal) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while ((days[dayKey(d)] ?? 0) >= goal) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  /// Najduži niz ispunjenog cilja.
  static int bestGoalStreak(Map<String, int> days, int goal) {
    final keys = days.entries.where((e) => e.value >= goal).map((e) => e.key).toList()..sort();
    var best = 0, run = 0;
    DateTime? prev;
    for (final k in keys) {
      final d = DateTime(int.parse(k.substring(0, 4)), int.parse(k.substring(4, 6)), int.parse(k.substring(6, 8)));
      run = prev != null && d.difference(prev).inDays == 1 ? run + 1 : 1;
      if (run > best) best = run;
      prev = d;
    }
    return best;
  }

  /// Dostignuća: ključ, ikona (ime), uslov ispunjen ili ne, napredak.
  static List<Achievement> achievements(
    Score s, {
    required int goal,
    required int bestHabitStreak,
    required int sharedProjects,
  }) {
    final best = bestGoalStreak(s.days, goal);
    Achievement a(String key, String icon, int value, int target) =>
        Achievement(key, icon, value.clamp(0, target), target);
    return [
      a('achFirst', 'check', s.done, 1),
      a('achTen', 'ten', s.done, 10),
      a('achHundred', 'hundred', s.done, 100),
      a('achFiveHundred', 'trophy', s.done, 500),
      a('achGoal3', 'flame', best, 3),
      a('achGoal7', 'flame', best, 7),
      a('achGoal30', 'crown', best, 30),
      a('achHabit7', 'habit', bestHabitStreak, 7),
      a('achHabit30', 'habit', bestHabitStreak, 30),
      a('achFocus', 'focus', s.focusMinutes, 600),
      a('achTeam', 'team', sharedProjects, 1),
      a('achEarly', 'sunrise', s.early, 10),
    ];
  }
}

/// Brojači s profila.
class Score {
  const Score({this.points = 0, this.done = 0, this.early = 0, this.focusMinutes = 0, this.days = const {}});

  factory Score.fromProfile(Map<String, dynamic> profile) {
    final m = profile['score'];
    if (m is! Map) return const Score();
    int n(Object? v) => v is num ? v.toInt() : 0;
    final days = <String, int>{};
    final raw = m['days'];
    if (raw is Map) {
      raw.forEach((k, v) {
        final c = n(v);
        if (c > 0) days[k.toString()] = c;
      });
    }
    return Score(
      points: n(m['points']).clamp(0, 1 << 30),
      done: n(m['done']).clamp(0, 1 << 30),
      early: n(m['early']).clamp(0, 1 << 30),
      focusMinutes: n(m['focus']).clamp(0, 1 << 30),
      days: days,
    );
  }

  final int points;
  final int done;

  /// Zadaci završeni prije 8 sati.
  final int early;
  final int focusMinutes;

  /// Broj završenih stvari po danu (ključ yyyymmdd).
  final Map<String, int> days;

  int get level => Rewards.levelOf(points);
  int today(DateTime now) => days[Rewards.dayKey(now)] ?? 0;
}

class Achievement {
  const Achievement(this.key, this.icon, this.value, this.target);

  final String key;
  final String icon;
  final int value;
  final int target;

  bool get unlocked => value >= target;
  double get progress => target == 0 ? 1 : value / target;
}

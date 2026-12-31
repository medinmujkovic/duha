import 'package:cloud_firestore/cloud_firestore.dart';

/// Navika: ponavlja se u izabrane dane u sedmici.
/// [log] sadrži dane kad je urađena, ključ je datum u obliku yyyymmdd.
/// Kategorije navika, s ikonom i bojom za prikaz.
enum HabitCategory {
  health('catHealth', 0xFF2E9E5B),
  fitness('catFitness', 0xFFE5484D),
  mind('catMind', 0xFF7C5CDB),
  learning('catLearning', 0xFF2F6FDB),
  work('catWork', 0xFF5B6B7F),
  home('catHome', 0xFFC77D15),
  social('catSocial', 0xFFD6409F),
  finance('catFinance', 0xFF0E8A8A),
  other('catOther', 0xFF7A7A7A);

  const HabitCategory(this.labelKey, this.color);

  final String labelKey;
  final int color;

  static HabitCategory parse(Object? v) =>
      HabitCategory.values.firstWhere((c) => c.name == v, orElse: () => HabitCategory.other);
}

class Habit {
  final String id;
  final String projectId;
  final String name;
  final String emoji;
  final int colorValue;

  /// Dani u sedmici (1 = ponedjeljak ... 7 = nedjelja).
  final List<int> days;

  /// Vrijeme podsjetnika "HH:MM" ili null.
  final String? reminder;
  final HabitCategory category;
  final Set<String> log;
  final bool archived;
  final DateTime? createdAt;

  const Habit({
    required this.id,
    required this.projectId,
    required this.name,
    this.emoji = '✅',
    this.colorValue = 0xFF0E7C66,
    this.days = const [1, 2, 3, 4, 5, 6, 7],
    this.reminder,
    this.category = HabitCategory.other,
    this.log = const {},
    this.archived = false,
    this.createdAt,
  });

  bool get daily => days.length == 7;

  factory Habit.fromDoc(String projectId, DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawLog = (d['log'] as Map?) ?? const {};
    final c = d['createdAt'];
    return Habit(
      id: doc.id,
      projectId: projectId,
      name: (d['name'] ?? '').toString(),
      emoji: (d['emoji'] ?? '✅').toString(),
      colorValue: (d['color'] as num?)?.toInt() ?? 0xFF0E7C66,
      days: ((d['days'] as List?) ?? const [1, 2, 3, 4, 5, 6, 7]).map((e) => (e as num).toInt()).toList(),
      reminder: d['reminder'] as String?,
      category: HabitCategory.parse(d['category']),
      log: {
        for (final e in rawLog.entries)
          if (e.value == true) e.key.toString(),
      },
      archived: d['archived'] == true,
      createdAt: c is Timestamp ? c.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'emoji': emoji,
    'color': colorValue,
    'days': days,
    'reminder': reminder,
    'category': category.name,
    'archived': archived,
  };

  Habit copyWith({
    String? name,
    String? emoji,
    int? colorValue,
    List<int>? days,
    String? reminder,
    bool clearReminder = false,
    HabitCategory? category,
    Set<String>? log,
    bool? archived,
  }) => Habit(
    id: id,
    projectId: projectId,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    colorValue: colorValue ?? this.colorValue,
    days: days ?? this.days,
    reminder: clearReminder ? null : (reminder ?? this.reminder),
    category: category ?? this.category,
    log: log ?? this.log,
    archived: archived ?? this.archived,
    createdAt: createdAt,
  );
}

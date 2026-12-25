import 'package:cloud_firestore/cloud_firestore.dart';

enum SprintStatus { planned, active, done }

DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : (v is DateTime ? v : null);

class Sprint {
  final String id;
  final String spaceId;
  final String name;
  final String goal;
  final DateTime start;
  final DateTime end;
  final SprintStatus status;
  final String createdBy;

  const Sprint({
    required this.id,
    required this.spaceId,
    required this.name,
    this.goal = '',
    required this.start,
    required this.end,
    this.status = SprintStatus.planned,
    this.createdBy = '',
  });

  factory Sprint.fromDoc(String spaceId, DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final now = DateTime.now();
    return Sprint(
      id: doc.id,
      spaceId: spaceId,
      name: (d['name'] ?? '').toString(),
      goal: (d['goal'] ?? '').toString(),
      start: _date(d['start']) ?? now,
      end: _date(d['end']) ?? now.add(const Duration(days: 14)),
      status: SprintStatus.values.firstWhere((s) => s.name == d['status'],
          orElse: () => SprintStatus.planned),
      createdBy: (d['createdBy'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'goal': goal,
        'start': Timestamp.fromDate(start),
        'end': Timestamp.fromDate(end),
        'status': status.name,
        'createdBy': createdBy,
      };
}

class Milestone {
  final String text;
  final bool done;

  const Milestone({required this.text, this.done = false});

  factory Milestone.fromMap(Map<String, dynamic> m) =>
      Milestone(text: (m['text'] ?? '').toString(), done: m['done'] == true);

  Map<String, dynamic> toMap() => {'text': text, 'done': done};
}

/// Dugoročni cilj, povezan s projektima, navikama i ključnim koracima.
class Goal {
  final String id;
  final String spaceId;
  final String title;
  final String description;
  final DateTime? targetDate;
  final List<String> projectIds;
  final List<String> habitIds;
  final List<Milestone> milestones;
  final int colorValue;
  final bool achieved;
  final String createdBy;

  const Goal({
    required this.id,
    required this.spaceId,
    required this.title,
    this.description = '',
    this.targetDate,
    this.projectIds = const [],
    this.habitIds = const [],
    this.milestones = const [],
    this.colorValue = 0xFFEF6C00,
    this.achieved = false,
    this.createdBy = '',
  });

  factory Goal.fromDoc(String spaceId, DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Goal(
      id: doc.id,
      spaceId: spaceId,
      title: (d['title'] ?? '').toString(),
      description: (d['description'] ?? '').toString(),
      targetDate: _date(d['targetDate']),
      projectIds: List<String>.from(d['projectIds'] ?? const []),
      habitIds: List<String>.from(d['habitIds'] ?? const []),
      milestones: ((d['milestones'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => Milestone.fromMap(m.cast<String, dynamic>()))
          .toList(),
      colorValue: (d['color'] as num?)?.toInt() ?? 0xFFEF6C00,
      achieved: d['achieved'] == true,
      createdBy: (d['createdBy'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'description': description,
        'targetDate': targetDate == null ? null : Timestamp.fromDate(targetDate!),
        'projectIds': projectIds,
        'habitIds': habitIds,
        'milestones': milestones.map((m) => m.toMap()).toList(),
        'color': colorValue,
        'achieved': achieved,
        'createdBy': createdBy,
      };
}

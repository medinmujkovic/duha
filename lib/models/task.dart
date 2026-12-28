import 'package:cloud_firestore/cloud_firestore.dart';

/// Vrsta zadatka.
/// * [single]: radi ga jedna ili više osoba, završava se jednim potezom.
/// * [shared]: svaki dodijeljeni član ima svoj dio; zadatak se sam zatvara
///   kad svi označe svoj dio.
/// * [anyone]: zatvara ga prvi član koji ga uradi.
enum TaskType { single, shared, anyone }

enum TaskStatus { todo, inProgress, done }

/// Ponavljanje: [interval] je svakih N dana ([TaskItem.repeatEvery]),
/// [weekdays] su radni dani (ponedjeljak do petak), [days] izabrani dani u
/// sedmici ([TaskItem.repeatDays], 1 je ponedjeljak).
enum Recurrence { none, daily, weekdays, weekly, days, interval, monthly }

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

DateTime? _toDate(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  return null;
}

class TaskPart {
  final bool done;
  final DateTime? doneAt;

  const TaskPart({this.done = false, this.doneAt});

  factory TaskPart.fromMap(Map<String, dynamic>? m) => TaskPart(
        done: m?['done'] == true,
        doneAt: _toDate(m?['doneAt']),
      );

  Map<String, dynamic> toMap() => {
        'done': done,
        'doneAt': doneAt == null ? null : Timestamp.fromDate(doneAt!),
      };
}

class ChecklistItem {
  final String text;
  final bool done;

  const ChecklistItem({required this.text, this.done = false});

  factory ChecklistItem.fromMap(Map<String, dynamic> m) =>
      ChecklistItem(text: (m['text'] ?? '').toString(), done: m['done'] == true);

  Map<String, dynamic> toMap() => {'text': text, 'done': done};

  ChecklistItem copyWith({String? text, bool? done}) =>
      ChecklistItem(text: text ?? this.text, done: done ?? this.done);
}

class TaskLink {
  final String title;
  final String url;

  const TaskLink({required this.title, required this.url});

  factory TaskLink.fromMap(Map<String, dynamic> m) => TaskLink(
        title: (m['title'] ?? '').toString(),
        url: (m['url'] ?? '').toString(),
      );

  Map<String, dynamic> toMap() => {'title': title, 'url': url};
}

class TaskItem {
  final String id;
  final String spaceId;
  final String? projectId;
  final String? sprintId;
  final String title;
  final String description;
  final TaskType type;
  final TaskStatus status;
  final List<String> assigneeIds;
  final Map<String, TaskPart> parts;
  final int priority; // 0 nizak, 1 srednji, 2 visok, 3 hitno
  final DateTime? dueDate;
  final bool hasDueTime;
  final List<String> tags;
  final List<ChecklistItem> checklist;
  final List<TaskLink> links;
  final Recurrence recurrence;
  final int repeatEvery;
  final List<int> repeatDays;

  /// Ukupno minuta fokusiranog rada na zadatku (Pomodoro).
  final int focusMinutes;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final String? completedBy;
  final int commentCount;

  const TaskItem({
    required this.id,
    required this.spaceId,
    this.projectId,
    this.sprintId,
    required this.title,
    this.description = '',
    this.type = TaskType.single,
    this.status = TaskStatus.todo,
    this.assigneeIds = const [],
    this.parts = const {},
    this.priority = 1,
    this.dueDate,
    this.hasDueTime = false,
    this.tags = const [],
    this.checklist = const [],
    this.links = const [],
    this.recurrence = Recurrence.none,
    this.repeatEvery = 1,
    this.repeatDays = const [],
    this.focusMinutes = 0,
    required this.createdBy,
    this.createdAt,
    this.completedAt,
    this.completedBy,
    this.commentCount = 0,
  });

  bool get isDone => status == TaskStatus.done;

  factory TaskItem.fromDoc(String spaceId, DocumentSnapshot<Map<String, dynamic>> doc) =>
      TaskItem.fromMap(spaceId, doc.id, doc.data() ?? const {});

  factory TaskItem.fromMap(String spaceId, String id, Map<String, dynamic> d) {
    final rawParts = (d['parts'] as Map?)?.cast<String, dynamic>() ?? const {};
    return TaskItem(
      id: id,
      spaceId: spaceId,
      projectId: d['projectId'] as String?,
      sprintId: d['sprintId'] as String?,
      title: (d['title'] ?? '').toString(),
      description: (d['description'] ?? '').toString(),
      type: _enumByName(TaskType.values, d['type'], TaskType.single),
      status: _enumByName(TaskStatus.values, d['status'], TaskStatus.todo),
      assigneeIds: List<String>.from(d['assigneeIds'] ?? const []),
      parts: rawParts.map((k, v) =>
          MapEntry(k, TaskPart.fromMap((v as Map?)?.cast<String, dynamic>()))),
      priority: (d['priority'] as num?)?.toInt() ?? 1,
      dueDate: _toDate(d['dueDate']),
      hasDueTime: d['hasDueTime'] == true,
      tags: List<String>.from(d['tags'] ?? const []),
      checklist: ((d['checklist'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => ChecklistItem.fromMap(m.cast<String, dynamic>()))
          .toList(),
      links: ((d['links'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => TaskLink.fromMap(m.cast<String, dynamic>()))
          .toList(),
      recurrence: _enumByName(Recurrence.values, d['recurrence'], Recurrence.none),
      repeatEvery: ((d['repeatEvery'] as num?)?.toInt() ?? 1).clamp(1, 365),
      repeatDays: [
        for (final x in (d['repeatDays'] as List?) ?? const [])
          if (x is num && x >= 1 && x <= 7) x.toInt(),
      ]..sort(),
      focusMinutes: (d['focusMinutes'] as num?)?.toInt() ?? 0,
      createdBy: (d['createdBy'] ?? '').toString(),
      createdAt: _toDate(d['createdAt']),
      completedAt: _toDate(d['completedAt']),
      completedBy: d['completedBy'] as String?,
      commentCount: (d['commentCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// Podaci za upis u Firestore (bez id i spaceId, koji su u putanji).
  Map<String, dynamic> toMap() => {
        'projectId': projectId,
        'sprintId': sprintId,
        'title': title,
        'description': description,
        'type': type.name,
        'status': status.name,
        'assigneeIds': assigneeIds,
        'parts': parts.map((k, v) => MapEntry(k, v.toMap())),
        'priority': priority,
        'dueDate': dueDate == null ? null : Timestamp.fromDate(dueDate!),
        'hasDueTime': hasDueTime,
        'tags': tags,
        'checklist': checklist.map((c) => c.toMap()).toList(),
        'links': links.map((l) => l.toMap()).toList(),
        'recurrence': recurrence.name,
        'repeatEvery': repeatEvery,
        'repeatDays': repeatDays,
        'createdBy': createdBy,
        'completedAt': completedAt == null ? null : Timestamp.fromDate(completedAt!),
        'completedBy': completedBy,
        'commentCount': commentCount,
      };

  TaskItem copyWith({
    String? id,
    String? projectId,
    bool clearProject = false,
    String? sprintId,
    bool clearSprint = false,
    String? title,
    String? description,
    TaskType? type,
    TaskStatus? status,
    List<String>? assigneeIds,
    Map<String, TaskPart>? parts,
    int? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? hasDueTime,
    List<String>? tags,
    List<ChecklistItem>? checklist,
    List<TaskLink>? links,
    Recurrence? recurrence,
    int? repeatEvery,
    List<int>? repeatDays,
    int? focusMinutes,
    String? createdBy,
    DateTime? completedAt,
    bool clearCompleted = false,
    String? completedBy,
    int? commentCount,
  }) =>
      TaskItem(
        id: id ?? this.id,
        spaceId: spaceId,
        projectId: clearProject ? null : (projectId ?? this.projectId),
        sprintId: clearSprint ? null : (sprintId ?? this.sprintId),
        title: title ?? this.title,
        description: description ?? this.description,
        type: type ?? this.type,
        status: status ?? this.status,
        assigneeIds: assigneeIds ?? this.assigneeIds,
        parts: parts ?? this.parts,
        priority: priority ?? this.priority,
        dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
        hasDueTime: hasDueTime ?? this.hasDueTime,
        tags: tags ?? this.tags,
        checklist: checklist ?? this.checklist,
        links: links ?? this.links,
        recurrence: recurrence ?? this.recurrence,
        repeatEvery: repeatEvery ?? this.repeatEvery,
        repeatDays: repeatDays ?? this.repeatDays,
        focusMinutes: focusMinutes ?? this.focusMinutes,
        createdBy: createdBy ?? this.createdBy,
        createdAt: createdAt,
        completedAt: clearCompleted ? null : (completedAt ?? this.completedAt),
        completedBy: clearCompleted ? null : (completedBy ?? this.completedBy),
        commentCount: commentCount ?? this.commentCount,
      );
}

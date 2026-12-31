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

Timestamp? _ts(DateTime? d) => d == null ? null : Timestamp.fromDate(d);

class TaskPart {
  final bool done;
  final DateTime? doneAt;

  const TaskPart({this.done = false, this.doneAt});

  factory TaskPart.fromMap(Map<String, dynamic>? m) =>
      TaskPart(done: m?['done'] == true, doneAt: _toDate(m?['doneAt']));

  Map<String, dynamic> toMap() => {'done': done, 'doneAt': _ts(doneAt)};
}

class TaskLink {
  final String title;
  final String url;

  const TaskLink({required this.title, required this.url});

  factory TaskLink.fromMap(Map<String, dynamic> m) =>
      TaskLink(title: (m['title'] ?? '').toString(), url: (m['url'] ?? '').toString());

  Map<String, dynamic> toMap() => {'title': title, 'url': url};
}

class TaskItem {
  /// Najviše podsjetnika po zadatku.
  static const maxReminders = 5;

  final String id;

  /// Projekat (ili Inbox) kojem zadatak pripada.
  final String projectId;
  final String? sectionId;

  /// Nadređeni zadatak, ako je ovo podzadatak.
  final String? parentId;
  final String? sprintId;
  final String title;

  /// Opis; red koji počinje s "[ ]" ili "[x]" je stavka za štikliranje.
  final String description;
  final TaskType type;
  final TaskStatus status;
  final List<String> assigneeIds;
  final Map<String, TaskPart> parts;
  final int priority; // 0 nizak, 1 srednji, 2 visok, 3 hitno

  /// Rok, odnosno početak kad postoji [endDate].
  final DateTime? dueDate;
  final bool hasDueTime;

  /// Kraj termina ili višednevnog zadatka.
  final DateTime? endDate;

  /// Podsjetnici u minutama prije roka (0 = u vrijeme roka).
  final List<int> reminders;

  /// Procjena trajanja u minutama (0 = bez procjene).
  final int estimateMinutes;
  final List<String> tags;
  final List<TaskLink> links;
  final Recurrence recurrence;
  final int repeatEvery;
  final List<int> repeatDays;

  /// Zadaci istog projekta koji moraju biti završeni prije ovoga.
  final List<String> blockedBy;

  /// Vrijednosti vlastitih polja projekta, po ID-u polja.
  final Map<String, Object?> custom;

  /// Broj direktnih podzadataka i koliko ih je završeno.
  final int subCount;
  final int subDone;

  /// Ukupno minuta fokusiranog rada na zadatku (Pomodoro).
  final int focusMinutes;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final String? completedBy;
  final int commentCount;

  /// Zadatak iz ranije verzije ima zasebnu kontrolnu listu; ona je prebačena
  /// u opis, a pri sljedećem upisu se briše iz baze.
  final bool hasLegacyChecklist;

  const TaskItem({
    required this.id,
    required this.projectId,
    this.sectionId,
    this.parentId,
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
    this.endDate,
    this.reminders = const [],
    this.estimateMinutes = 0,
    this.tags = const [],
    this.links = const [],
    this.recurrence = Recurrence.none,
    this.repeatEvery = 1,
    this.repeatDays = const [],
    this.blockedBy = const [],
    this.custom = const {},
    this.subCount = 0,
    this.subDone = 0,
    this.focusMinutes = 0,
    required this.createdBy,
    this.createdAt,
    this.completedAt,
    this.completedBy,
    this.commentCount = 0,
    this.hasLegacyChecklist = false,
  });

  bool get isDone => status == TaskStatus.done;
  bool get isSubtask => parentId != null;

  factory TaskItem.fromDoc(String projectId, DocumentSnapshot<Map<String, dynamic>> doc) =>
      TaskItem.fromMap(projectId, doc.id, doc.data() ?? const {});

  factory TaskItem.fromMap(String projectId, String id, Map<String, dynamic> d) {
    final rawParts = (d['parts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final legacy = [
      for (final m in (d['checklist'] as List?) ?? const [])
        if (m is Map) '${m['done'] == true ? '[x]' : '[ ]'} ${m['text'] ?? ''}',
    ];
    var description = (d['description'] ?? '').toString();
    if (legacy.isNotEmpty) {
      description = [if (description.isNotEmpty) description, ...legacy].join('\n');
    }
    return TaskItem(
      id: id,
      projectId: projectId,
      // Ranija verzija je sekciju zvala "projectId" (projekat unutar grupe).
      sectionId: (d.containsKey('sectionId') ? d['sectionId'] : d['projectId']) as String?,
      parentId: d['parentId'] as String?,
      sprintId: d['sprintId'] as String?,
      title: (d['title'] ?? '').toString(),
      description: description,
      type: _enumByName(TaskType.values, d['type'], TaskType.single),
      status: _enumByName(TaskStatus.values, d['status'], TaskStatus.todo),
      assigneeIds: List<String>.from(d['assigneeIds'] ?? const []),
      parts: rawParts.map((k, v) => MapEntry(k, TaskPart.fromMap((v as Map?)?.cast<String, dynamic>()))),
      priority: ((d['priority'] as num?)?.toInt() ?? 1).clamp(0, 3),
      dueDate: _toDate(d['dueDate']),
      hasDueTime: d['hasDueTime'] == true,
      endDate: _toDate(d['endDate']),
      reminders: [
        for (final x in (d['reminders'] as List?) ?? const [])
          if (x is num && x >= 0) x.toInt(),
      ]..sort(),
      estimateMinutes: (d['estimateMinutes'] as num?)?.toInt() ?? 0,
      tags: List<String>.from(d['tags'] ?? const []),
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
      blockedBy: List<String>.from(d['blockedBy'] ?? const []),
      custom: ((d['custom'] as Map?) ?? const {}).map((k, v) => MapEntry(k.toString(), v)),
      subCount: (d['subCount'] as num?)?.toInt() ?? 0,
      subDone: (d['subDone'] as num?)?.toInt() ?? 0,
      focusMinutes: (d['focusMinutes'] as num?)?.toInt() ?? 0,
      createdBy: (d['createdBy'] ?? '').toString(),
      createdAt: _toDate(d['createdAt']),
      completedAt: _toDate(d['completedAt']),
      completedBy: d['completedBy'] as String?,
      commentCount: (d['commentCount'] as num?)?.toInt() ?? 0,
      hasLegacyChecklist: legacy.isNotEmpty,
    );
  }

  /// Podaci za upis u Firestore (bez id i projectId, koji su u putanji).
  /// Brojači podzadataka i komentara se ovdje ne upisuju; mijenjaju se
  /// samo uvećanjem, da istovremeni upisi ne pregaze jedan drugog.
  Map<String, dynamic> toMap() => {
    'sectionId': sectionId,
    'parentId': parentId,
    'sprintId': sprintId,
    'title': title,
    'description': description,
    'type': type.name,
    'status': status.name,
    'assigneeIds': assigneeIds,
    'parts': parts.map((k, v) => MapEntry(k, v.toMap())),
    'priority': priority,
    'dueDate': _ts(dueDate),
    'hasDueTime': hasDueTime,
    'endDate': _ts(endDate),
    'reminders': reminders,
    'estimateMinutes': estimateMinutes,
    'tags': tags,
    'links': links.map((l) => l.toMap()).toList(),
    'recurrence': recurrence.name,
    'repeatEvery': repeatEvery,
    'repeatDays': repeatDays,
    'blockedBy': blockedBy,
    'custom': custom,
    'createdBy': createdBy,
    'completedAt': _ts(completedAt),
    'completedBy': completedBy,
  };

  TaskItem copyWith({
    String? id,
    String? projectId,
    String? sectionId,
    bool clearSection = false,
    String? parentId,
    bool clearParent = false,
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
    DateTime? endDate,
    bool clearEndDate = false,
    List<int>? reminders,
    int? estimateMinutes,
    List<String>? tags,
    List<TaskLink>? links,
    Recurrence? recurrence,
    int? repeatEvery,
    List<int>? repeatDays,
    List<String>? blockedBy,
    Map<String, Object?>? custom,
    int? subCount,
    int? subDone,
    int? focusMinutes,
    String? createdBy,
    DateTime? completedAt,
    bool clearCompleted = false,
    String? completedBy,
    int? commentCount,
  }) => TaskItem(
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    sectionId: clearSection ? null : (sectionId ?? this.sectionId),
    parentId: clearParent ? null : (parentId ?? this.parentId),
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
    endDate: (clearEndDate || clearDueDate) ? null : (endDate ?? this.endDate),
    reminders: reminders ?? this.reminders,
    estimateMinutes: estimateMinutes ?? this.estimateMinutes,
    tags: tags ?? this.tags,
    links: links ?? this.links,
    recurrence: recurrence ?? this.recurrence,
    repeatEvery: repeatEvery ?? this.repeatEvery,
    repeatDays: repeatDays ?? this.repeatDays,
    blockedBy: blockedBy ?? this.blockedBy,
    custom: custom ?? this.custom,
    subCount: subCount ?? this.subCount,
    subDone: subDone ?? this.subDone,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    createdBy: createdBy ?? this.createdBy,
    createdAt: createdAt,
    completedAt: clearCompleted ? null : (completedAt ?? this.completedAt),
    completedBy: clearCompleted ? null : (completedBy ?? this.completedBy),
    commentCount: commentCount ?? this.commentCount,
    hasLegacyChecklist: hasLegacyChecklist,
  );
}

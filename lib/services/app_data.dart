import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/goal_logic.dart';
import '../logic/habit_logic.dart';
import '../logic/rewards.dart';
import '../logic/task_logic.dart';
import '../logic/task_tree.dart';
import '../models/habit.dart';
import '../models/message.dart';
import '../models/activity.dart';
import '../models/project.dart';
import '../models/sprint.dart';
import '../models/task.dart';
import 'premium.dart';
import 'repository.dart';

// Metode pristupa bazi su proširenja (extension) u dijelovima biblioteke
// repository; izvoz ih čini dostupnim svakom ekranu koji koristi AppData.
export 'repository.dart';

/// Žive podatke korisnika (projekti, zadaci, navike, ciljevi) drži na
/// jednom mjestu, za sve ekrane, podsjetnike, widget i obavještenja.
class AppData extends ChangeNotifier {
  AppData({required this.repo, required this.uid, required this.displayName, this.email, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _projectsSub = repo.streamMyProjects(uid).listen(_onProjects, onError: _onError);
    _profileWatch = _Watch<Map<String, dynamic>>(() => repo.streamProfile(uid), (p) {
      _profile = p;
      notifyListeners();
    }, (_) {});
    _templatesWatch = _Watch<List<Map<String, dynamic>>>(() => repo.streamTemplates(uid), (t) {
      _templates = t;
      notifyListeners();
    }, (_) {});
    _scheduleMidnight();
  }

  final Repository repo;
  final String uid;
  final String? email;
  String displayName;
  final DateTime Function() _clock;

  DateTime get now => _clock();

  late final DateTime _startedAt = _clock();
  StreamSubscription<List<Project>>? _projectsSub;
  final Map<String, List<_Watch<Object?>>> _subs = {};
  final Map<String, _Watch<List<TaskItem>>> _doneTodaySubs = {};
  Timer? _midnight;
  _Watch<Map<String, dynamic>>? _profileWatch;
  _Watch<List<Map<String, dynamic>>>? _templatesWatch;
  Map<String, dynamic> _profile = const {};
  List<Map<String, dynamic>> _templates = const [];

  final Map<String, List<TaskItem>> _open = {};
  final Map<String, List<TaskItem>> _doneToday = {};
  final Map<String, List<Goal>> _goals = {};
  final Map<String, DateTime> _lastMessage = {};
  List<Habit> _habits = const [];
  TaskTree? _tree;

  final Set<String> _reconcileTried = {};
  final Set<String> _upgradeTried = {};
  final Set<String> _seenActivity = {};
  final StreamController<(Project, Activity)> _events = StreamController.broadcast();

  List<Project> _projects = const [];
  bool _loaded = false;
  Object? error;

  // ---------- Projekti ----------

  bool get loaded => _loaded;

  /// Inbox i svi projekti (Inbox prvi).
  List<Project> get projects => _projects;

  /// Projekti bez Inboxa.
  List<Project> get realProjects => _projects.where((p) => !p.isInbox).toList();
  List<Project> get sharedProjects => _projects.where((p) => p.isShared).toList();
  Project? get inbox => _firstWhere(_projects, (p) => p.isInbox);
  Project? projectById(String id) => _firstWhere(_projects, (p) => p.id == id);

  static T? _firstWhere<T>(Iterable<T> it, bool Function(T) test) {
    for (final x in it) {
      if (test(x)) return x;
    }
    return null;
  }

  /// Aktivnosti drugih koje se tiču korisnika (dodjela, spominjanje,
  /// završen zajednički zadatak), za kratko obavještenje u aplikaciji.
  Stream<(Project, Activity)> get events => _events.stream;

  // ---------- Zadaci ----------

  /// Stablo svih otvorenih zadataka (za podzadatke i putanju).
  TaskTree get tree => _tree ??= TaskTree(_allOpenUnsorted());

  List<TaskItem> get allOpenTasks => _allOpenUnsorted()..sort(TaskLogic.compare);

  List<TaskItem> openIn(String projectId) => _openOf(projectId)..sort(TaskLogic.compare);

  /// Koliko dugo se zadatak napravljen na ovom uređaju prikazuje prije nego
  /// ga baza vrati (ako ga server odbije, nestane nakon ovoga).
  static const _optimisticFor = Duration(minutes: 2);

  /// Zadaci napravljeni na ovom uređaju koje tok baze još nije vratio, npr.
  /// u projektu koji server još nije potvrdio. Prikazuju se odmah.
  final Map<String, (TaskItem, DateTime)> _optimistic = {};

  List<TaskItem> _openOf(String projectId) {
    final real = _open[projectId] ?? const <TaskItem>[];
    final cutoff = now.subtract(_optimisticFor);
    final ids = {for (final t in real) t.id};
    return [
      ...real,
      for (final (t, at) in _optimistic.values)
        if (t.projectId == projectId && !ids.contains(t.id) && at.isAfter(cutoff)) t,
    ];
  }

  List<TaskItem> _allOpenUnsorted() => [
    for (final p in {..._open.keys, ..._optimistic.values.map((e) => e.$1.projectId)}) ..._openOf(p),
  ];

  /// Pravi projekat (i zadatke iz šablona) bez čekanja servera; sve se
  /// odmah vidi. Vraća ID projekta.
  Future<String> createProject({
    required String name,
    String emoji = '',
    int? color,
    List<String> sections = const [],
    List<TaskItem> tasks = const [],
  }) {
    return repo.createProject(
      name: name,
      emoji: emoji,
      color: color ?? Project.defaultColor,
      uid: uid,
      memberName: displayName,
      sections: sections,
      tasks: tasks,
      wait: false,
      onTasks: (created) {
        for (final t in created) {
          _optimistic[taskKey(t)] = (t, now);
        }
        notifyListeners();
      },
    );
  }

  /// Pravi zadatak i odmah ga prikazuje. Vraća ID zadatka.
  String createTask(TaskItem t, {List<String> mentions = const []}) {
    final id = repo.createTask(t, displayName, mentions: mentions);
    final created = t.copyWith(id: id);
    if (!created.isDone) _optimistic[taskKey(created)] = (created, now);
    notifyListeners();
    return id;
  }

  /// Otvoreni podzadaci, njihovi podzadaci i dalje.
  List<TaskItem> openDescendants(TaskItem t) => tree.descendantsOf(t);

  /// Putanja do zadatka: nadređeni zadaci od vrha.
  List<TaskItem> ancestors(TaskItem t) => tree.ancestorsOf(t);

  Set<String> _openIdsIn(String projectId) => {for (final t in _openOf(projectId)) t.id};

  /// Otvoreni zadaci koje [t] čeka.
  List<TaskItem> blockersOf(TaskItem t) => [for (final id in t.blockedBy) ?tree.byId(t.projectId, id)];

  bool isBlocked(TaskItem t) => TaskLogic.isBlocked(t, _openIdsIn(t.projectId));

  /// Zadatak se tiče korisnika: u Inboxu i projektu bez drugih članova
  /// svi zadaci, u podijeljenom projektu oni dodijeljeni njemu.
  bool isMine(TaskItem t) => TaskLogic.isMine(t, uid, personal: !(projectById(t.projectId)?.isShared ?? false));

  List<TaskItem> get myTasks => allOpenTasks.where(isMine).toList();

  List<TaskItem> get waitingOnOthers => allOpenTasks
      .where((t) => t.type == TaskType.shared && t.parts[uid]?.done == true && !TaskLogic.allPartsDone(t))
      .toList();

  /// Zadaci koje je korisnik završio danas (svi projekti).
  List<TaskItem> get doneToday => _doneToday.values
      .expand((l) => l)
      .where((t) => t.completedBy == uid || !(projectById(t.projectId)?.isShared ?? false))
      .toList();

  // ---------- Oznake ----------

  /// Lični stil oznake: boja i emoji (ako ih je korisnik podesio).
  ({int color, String emoji})? tagStyle(String tag) {
    final all = _profile['tagStyles'];
    if (all is! Map) return null;
    final m = all[tag];
    if (m is! Map) return null;
    return (color: (m['color'] as num?)?.toInt() ?? 0, emoji: (m['emoji'] ?? '').toString());
  }

  /// Sve oznake koje se koriste u otvorenim zadacima ili imaju stil.
  List<String> get allTags {
    final set = <String>{for (final t in allOpenTasks) ...t.tags};
    final styles = _profile['tagStyles'];
    if (styles is Map) set.addAll(styles.keys.map((k) => k.toString()));
    return set.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  // ---------- Ciljevi i navike ----------

  List<Goal> get allGoals => _goals.values.expand((l) => l).toList();
  List<Goal> goalsIn(String projectId) => _goals[projectId] ?? const [];

  double goalProgress(Goal g) => GoalLogic.progress(
    g,
    projects: {for (final p in _projects) p.id: p},
    habits: {for (final h in _habits) h.id: h},
    now: now,
  );

  List<Habit> get habits => _habits;
  List<Habit> get habitsToday => HabitLogic.dueOn(_habits, now);

  // ---------- Plan dana i šabloni ----------

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  static String taskKey(TaskItem t) => '${t.projectId}/${t.id}';

  /// Zadaci koje je korisnik izabrao za danas (prazno ako plan nije za danas).
  Set<String> get myDayKeys {
    final m = _profile['myDay'];
    if (m is! Map || m['date'] != dayKey(now)) return const {};
    return {for (final k in (m['tasks'] as List?) ?? const []) k.toString()};
  }

  List<TaskItem> get myDayTasks {
    final keys = myDayKeys;
    return allOpenTasks.where((t) => keys.contains(taskKey(t))).toList();
  }

  Future<void> setMyDay(Iterable<TaskItem> tasks) =>
      repo.setMyDay(uid, dayKey(now), [for (final t in tasks) taskKey(t)]);

  Future<void> toggleMyDay(TaskItem t) {
    final keys = {...myDayKeys};
    final k = taskKey(t);
    keys.contains(k) ? keys.remove(k) : keys.add(k);
    return repo.setMyDay(uid, dayKey(now), keys.toList());
  }

  List<Map<String, dynamic>> get templates => _templates;

  /// Bodovi, nivoi i dnevni niz (brojači s profila).
  Score get score => Score.fromProfile(_profile);

  /// Plan korisnika (sve je trenutno besplatno).
  Plan get plan => Premium.planOf(_profile);

  // ---------- Chat ----------

  DateTime? lastMessageAt(String projectId) => _lastMessage[projectId];

  // ---------- Praćenje ----------

  void setDisplayName(String name) {
    displayName = name;
    notifyListeners();
  }

  void _onError(Object e) {
    debugPrint('AppData: $e');
    error = e;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    _tree = null;
    super.notifyListeners();
  }

  /// Prati jedan tok podataka projekta. Nakon greške se ponovo pretplati
  /// (rastuće čekanje), a tek ako ne uspije ni tada, greška se prikaže.
  void _watch<T>(String projectId, Stream<T> Function() open, void Function(T) onData) {
    final w = _Watch<T>(open, (v) {
      onData(v);
      notifyListeners();
    }, _onError);
    (_subs[projectId] ??= []).add(w as _Watch<Object?>);
  }

  void _onProjects(List<Project> projects) {
    _projects = projects;
    _loaded = true;
    error = null;
    final ids = projects.map((p) => p.id).toSet();

    for (final id in _subs.keys.where((k) => !ids.contains(k)).toList()) {
      for (final w in _subs.remove(id)!) {
        w.cancel();
      }
      _doneTodaySubs.remove(id)?.cancel();
      _open.remove(id);
      _doneToday.remove(id);
      _goals.remove(id);
      _lastMessage.remove(id);
    }

    for (final p in projects) {
      _upgradeIfLegacy(p);
      // Novi projekat (upravo napravljen ili tek pridružen) pratimo tek kad
      // ga server potvrdi; ranije bi pravila odbila čitanje njegovih podataka.
      if (_subs.containsKey(p.id) || !p.synced) continue;
      _watch<List<TaskItem>>(p.id, () => repo.streamOpenTasks(p.id), (tasks) {
        _open[p.id] = tasks;
        final ids = {for (final t in tasks) t.id};
        _optimistic.removeWhere((_, v) => v.$1.projectId == p.id && ids.contains(v.$1.id));
        _reconcileIfNeeded(tasks);
      });
      _watch<List<Goal>>(p.id, () => repo.streamGoals(p.id), (g) => _goals[p.id] = g);
      if (p.isInbox) {
        _watch<List<Habit>>(p.id, () => repo.streamHabits(p.id), (h) => _habits = h);
      } else {
        _watch<List<Activity>>(p.id, () => repo.streamActivity(p.id, limit: 5), (acts) => _onActivity(p.id, acts));
        _watch<List<Message>>(p.id, () => repo.streamMessages(p.id, limit: 1), (m) {
          final at = m.isEmpty ? null : m.first.createdAt;
          if (at != null) _lastMessage[p.id] = at;
        });
      }
      _subscribeDoneToday(p.id);
    }
    notifyListeners();
  }

  /// Projekat iz ranije verzije (bez sekcija) prebacuje se jednom.
  void _upgradeIfLegacy(Project p) {
    if (p.hasSections || !p.synced || !p.canManage(uid) || !_upgradeTried.add(p.id)) return;
    repo.upgradeLegacyProject(p).catchError((Object e) => debugPrint('Upgrade failed: $e'));
  }

  void _subscribeDoneToday(String projectId) {
    _doneTodaySubs.remove(projectId)?.cancel();
    final n = now;
    _doneTodaySubs[projectId] = _Watch<List<TaskItem>>(
      () => repo.streamDoneSince(projectId, DateTime(n.year, n.month, n.day)),
      (t) {
        _doneToday[projectId] = t;
        notifyListeners();
      },
      _onError,
    );
  }

  void _scheduleMidnight() {
    final n = now;
    final next = DateTime(n.year, n.month, n.day + 1, 0, 0, 5);
    _midnight = Timer(next.difference(n), () {
      for (final id in _doneTodaySubs.keys.toList()) {
        _subscribeDoneToday(id);
      }
      notifyListeners();
      _scheduleMidnight();
    });
  }

  void _onActivity(String projectId, List<Activity> acts) {
    final project = projectById(projectId);
    if (project == null) return;
    for (final a in acts.reversed) {
      if (!_seenActivity.add(a.id)) continue;
      final at = a.createdAt;
      if (a.actorId == uid || at == null || at.isBefore(_startedAt)) continue;
      if (a.targetIds.contains(uid)) _events.add((project, a));
    }
  }

  void _reconcileIfNeeded(List<TaskItem> tasks) {
    for (final t in tasks) {
      if (TaskLogic.needsReconcile(t) && t.assigneeIds.contains(uid) && _reconcileTried.add(taskKey(t))) {
        repo.reconcile(t, uid, displayName).catchError((Object e) {
          debugPrint('Reconcile failed: $e');
        });
      }
    }
  }

  @override
  void dispose() {
    _projectsSub?.cancel();
    _profileWatch?.cancel();
    _templatesWatch?.cancel();
    _midnight?.cancel();
    for (final l in _subs.values) {
      for (final w in l) {
        w.cancel();
      }
    }
    for (final s in _doneTodaySubs.values) {
      s.cancel();
    }
    _events.close();
    super.dispose();
  }
}

/// Jedna pretplata na tok, s ponovnim pokušajem nakon greške.
class _Watch<T> {
  _Watch(this._open, this._onData, this._onFail) {
    _start();
  }

  static const _delays = [1, 2, 4, 8, 15, 30];

  final Stream<T> Function() _open;
  final void Function(T) _onData;
  final void Function(Object) _onFail;
  StreamSubscription<T>? _sub;
  Timer? _retry;
  int _attempt = 0;
  bool _closed = false;

  void _start() {
    if (_closed) return;
    _sub = _open().listen(
      (v) {
        _attempt = 0;
        _onData(v);
      },
      onError: (Object e) {
        _sub?.cancel();
        if (_closed) return;
        if (_attempt >= _delays.length) {
          _onFail(e);
          return;
        }
        _retry = Timer(Duration(seconds: _delays[_attempt++]), _start);
      },
    );
  }

  void cancel() {
    _closed = true;
    _retry?.cancel();
    _sub?.cancel();
  }
}

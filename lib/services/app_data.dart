import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/goal_logic.dart';
import '../logic/habit_logic.dart';
import '../logic/task_logic.dart';
import '../models/habit.dart';
import '../models/message.dart';
import '../models/space.dart';
import '../models/sprint.dart';
import '../models/task.dart';
import 'repository.dart';

/// Žive podatke korisnika (prostori, zadaci, projekti, navike, ciljevi)
/// drži na jednom mjestu, za sve ekrane, podsjetnike i obavještenja.
class AppData extends ChangeNotifier {
  AppData({
    required this.repo,
    required this.uid,
    required this.displayName,
    this.email,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _spacesSub = repo.streamMySpaces(uid).listen(_onSpaces, onError: _onError);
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
  StreamSubscription<List<Space>>? _spacesSub;
  final Map<String, List<_Watch<Object?>>> _subs = {};
  final Map<String, _Watch<List<TaskItem>>> _doneTodaySubs = {};
  Timer? _midnight;
  _Watch<Map<String, dynamic>>? _profileWatch;
  _Watch<List<Map<String, dynamic>>>? _templatesWatch;
  Map<String, dynamic> _profile = const {};
  List<Map<String, dynamic>> _templates = const [];

  final Map<String, List<TaskItem>> _open = {};
  final Map<String, List<TaskItem>> _doneToday = {};
  final Map<String, List<Project>> _projects = {};
  final Map<String, List<Goal>> _goals = {};
  final Map<String, DateTime> _lastMessage = {};
  List<Habit> _habits = const [];

  final Set<String> _reconcileTried = {};
  final Set<String> _seenActivity = {};
  final StreamController<(Space, Activity)> _events = StreamController.broadcast();

  List<Space> _spaces = const [];
  bool _loaded = false;
  Object? error;

  // ---------- Prostori ----------

  bool get loaded => _loaded;
  List<Space> get spaces => _spaces;
  List<Space> get groups => _spaces.where((s) => !s.isPersonal).toList();
  Space? get personal => _firstWhere(_spaces, (s) => s.isPersonal);
  Space? spaceById(String id) => _firstWhere(_spaces, (s) => s.id == id);

  static T? _firstWhere<T>(Iterable<T> it, bool Function(T) test) {
    for (final x in it) {
      if (test(x)) return x;
    }
    return null;
  }

  /// Aktivnosti drugih koje se tiču korisnika (dodjela, spominjanje,
  /// završen zajednički zadatak), za kratko obavještenje u aplikaciji.
  Stream<(Space, Activity)> get events => _events.stream;

  // ---------- Zadaci ----------

  List<TaskItem> get allOpenTasks =>
      _open.values.expand((l) => l).toList()..sort(TaskLogic.compare);

  List<TaskItem> openIn(String spaceId) =>
      [...(_open[spaceId] ?? const <TaskItem>[])]..sort(TaskLogic.compare);

  List<TaskItem> get myTasks => allOpenTasks
      .where((t) =>
          TaskLogic.isMine(t, uid, personalSpace: spaceById(t.spaceId)?.isPersonal ?? false))
      .toList();

  List<TaskItem> get waitingOnOthers => allOpenTasks
      .where((t) =>
          t.type == TaskType.shared && t.parts[uid]?.done == true && !TaskLogic.allPartsDone(t))
      .toList();

  /// Zadaci koje je korisnik završio danas (svi prostori).
  List<TaskItem> get doneToday => _doneToday.values
      .expand((l) => l)
      .where((t) =>
          t.completedBy == uid || (spaceById(t.spaceId)?.isPersonal ?? false))
      .toList();

  // ---------- Projekti, ciljevi, navike ----------

  List<Project> projectsIn(String spaceId) => _projects[spaceId] ?? const [];
  List<Project> get allProjects => _projects.values.expand((l) => l).toList();
  Map<String, Project> get projectMap => {for (final p in allProjects) p.id: p};
  Project? projectById(String spaceId, String? id) =>
      id == null ? null : _firstWhere(projectsIn(spaceId), (p) => p.id == id);

  List<Goal> get allGoals => _goals.values.expand((l) => l).toList();
  List<Goal> goalsIn(String spaceId) => _goals[spaceId] ?? const [];

  double goalProgress(Goal g) => GoalLogic.progress(g,
      projects: projectMap, habits: {for (final h in _habits) h.id: h}, now: now);

  List<Habit> get habits => _habits;
  List<Habit> get habitsToday => HabitLogic.dueOn(_habits, now);

  // ---------- Plan dana i šabloni ----------

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  static String taskKey(TaskItem t) => '${t.spaceId}/${t.id}';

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

  // ---------- Chat ----------

  DateTime? lastMessageAt(String spaceId) => _lastMessage[spaceId];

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

  /// Prati jedan tok podataka prostora. Nakon greške se ponovo pretplati
  /// (rastuće čekanje), a tek ako ne uspije ni tada, greška se prikaže.
  void _watch<T>(String spaceId, Stream<T> Function() open, void Function(T) onData) {
    final w = _Watch<T>(open, (v) {
      onData(v);
      notifyListeners();
    }, _onError);
    (_subs[spaceId] ??= []).add(w as _Watch<Object?>);
  }

  void _onSpaces(List<Space> spaces) {
    _spaces = spaces;
    _loaded = true;
    error = null;
    final ids = spaces.map((s) => s.id).toSet();

    for (final id in _subs.keys.where((k) => !ids.contains(k)).toList()) {
      for (final w in _subs.remove(id)!) {
        w.cancel();
      }
      _doneTodaySubs.remove(id)?.cancel();
      _open.remove(id);
      _doneToday.remove(id);
      _projects.remove(id);
      _goals.remove(id);
      _lastMessage.remove(id);
    }

    for (final s in spaces) {
      // Novi prostor (upravo napravljen ili tek pridružen) pratimo tek kad
      // ga server potvrdi; ranije bi pravila odbila čitanje njegovih podataka.
      if (_subs.containsKey(s.id) || !s.synced) continue;
      _watch<List<TaskItem>>(s.id, () => repo.streamOpenTasks(s.id), (tasks) {
        _open[s.id] = tasks;
        _reconcileIfNeeded(tasks);
      });
      _watch<List<Project>>(s.id, () => repo.streamProjects(s.id), (p) => _projects[s.id] = p);
      _watch<List<Goal>>(s.id, () => repo.streamGoals(s.id), (g) => _goals[s.id] = g);
      if (s.isPersonal) {
        _watch<List<Habit>>(s.id, () => repo.streamHabits(s.id), (h) => _habits = h);
      } else {
        _watch<List<Activity>>(
            s.id, () => repo.streamActivity(s.id, limit: 5), (acts) => _onActivity(s.id, acts));
        _watch<List<Message>>(s.id, () => repo.streamMessages(s.id, limit: 1), (m) {
          final at = m.isEmpty ? null : m.first.createdAt;
          if (at != null) _lastMessage[s.id] = at;
        });
      }
      _subscribeDoneToday(s.id);
    }
    notifyListeners();
  }

  void _subscribeDoneToday(String spaceId) {
    _doneTodaySubs.remove(spaceId)?.cancel();
    final n = now;
    _doneTodaySubs[spaceId] = _Watch<List<TaskItem>>(
        () => repo.streamDoneSince(spaceId, DateTime(n.year, n.month, n.day)), (t) {
      _doneToday[spaceId] = t;
      notifyListeners();
    }, _onError);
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

  void _onActivity(String spaceId, List<Activity> acts) {
    final space = spaceById(spaceId);
    if (space == null) return;
    for (final a in acts.reversed) {
      if (!_seenActivity.add(a.id)) continue;
      final at = a.createdAt;
      if (a.actorId == uid || at == null || at.isBefore(_startedAt)) continue;
      if (a.targetIds.contains(uid)) _events.add((space, a));
    }
  }

  void _reconcileIfNeeded(List<TaskItem> tasks) {
    for (final t in tasks) {
      if (TaskLogic.needsReconcile(t) &&
          t.assigneeIds.contains(uid) &&
          _reconcileTried.add('${t.spaceId}/${t.id}')) {
        repo.reconcile(t, uid, displayName).catchError((Object e) {
          debugPrint('Reconcile failed: $e');
        });
      }
    }
  }

  @override
  void dispose() {
    _spacesSub?.cancel();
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
    _sub = _open().listen((v) {
      _attempt = 0;
      _onData(v);
    }, onError: (Object e) {
      _sub?.cancel();
      if (_closed) return;
      if (_attempt >= _delays.length) {
        _onFail(e);
        return;
      }
      _retry = Timer(Duration(seconds: _delays[_attempt++]), _start);
    });
  }

  void cancel() {
    _closed = true;
    _retry?.cancel();
    _sub?.cancel();
  }
}

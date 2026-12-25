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
  final Map<String, List<StreamSubscription<Object?>>> _subs = {};
  StreamSubscription<List<TaskItem>>? _doneTodaySub;
  final Map<String, StreamSubscription<List<TaskItem>>> _doneTodaySubs = {};
  Timer? _midnight;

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

  // ---------- Chat ----------

  DateTime? lastMessageAt(String spaceId) => _lastMessage[spaceId];

  // ---------- Praćenje ----------

  void setDisplayName(String name) {
    displayName = name;
    notifyListeners();
  }

  void _onError(Object e) {
    error = e;
    notifyListeners();
  }

  void _add(String spaceId, StreamSubscription<Object?> s) =>
      (_subs[spaceId] ??= []).add(s);

  void _onSpaces(List<Space> spaces) {
    _spaces = spaces;
    _loaded = true;
    error = null;
    final ids = spaces.map((s) => s.id).toSet();

    for (final id in _subs.keys.where((k) => !ids.contains(k)).toList()) {
      for (final s in _subs.remove(id)!) {
        s.cancel();
      }
      _doneTodaySubs.remove(id)?.cancel();
      _open.remove(id);
      _doneToday.remove(id);
      _projects.remove(id);
      _goals.remove(id);
      _lastMessage.remove(id);
    }

    for (final s in spaces) {
      if (_subs.containsKey(s.id)) continue;
      _add(s.id, repo.streamOpenTasks(s.id).listen((tasks) {
        _open[s.id] = tasks;
        _reconcileIfNeeded(tasks);
        notifyListeners();
      }, onError: _onError));
      _add(s.id, repo.streamProjects(s.id).listen((p) {
        _projects[s.id] = p;
        notifyListeners();
      }, onError: (_) {}));
      _add(s.id, repo.streamGoals(s.id).listen((g) {
        _goals[s.id] = g;
        notifyListeners();
      }, onError: (_) {}));
      if (s.isPersonal) {
        _add(s.id, repo.streamHabits(s.id).listen((h) {
          _habits = h;
          notifyListeners();
        }, onError: (_) {}));
      } else {
        _add(s.id, repo.streamActivity(s.id, limit: 5).listen(
              (acts) => _onActivity(s.id, acts),
              onError: (_) {},
            ));
        _add(s.id, repo.streamMessages(s.id, limit: 1).listen((List<Message> m) {
          final at = m.isEmpty ? null : m.first.createdAt;
          if (at != null) _lastMessage[s.id] = at;
          notifyListeners();
        }, onError: (_) {}));
      }
      _subscribeDoneToday(s.id);
    }
    notifyListeners();
  }

  void _subscribeDoneToday(String spaceId) {
    _doneTodaySubs.remove(spaceId)?.cancel();
    final n = now;
    _doneTodaySubs[spaceId] =
        repo.streamDoneSince(spaceId, DateTime(n.year, n.month, n.day)).listen((t) {
      _doneToday[spaceId] = t;
      notifyListeners();
    }, onError: (_) {});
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
    _doneTodaySub?.cancel();
    _midnight?.cancel();
    for (final l in _subs.values) {
      for (final s in l) {
        s.cancel();
      }
    }
    for (final s in _doneTodaySubs.values) {
      s.cancel();
    }
    _events.close();
    super.dispose();
  }
}

part of '../repository.dart';

/// Navike, sprintovi i ciljevi.
extension PlanningRepository on Repository {
  // ---------- Navike ----------

  Stream<List<Habit>> streamHabits(String projectId) => _sub(projectId, 'habits').snapshots().map(
    (q) => q.docs.map((d) => Habit.fromDoc(projectId, d)).where((h) => !h.archived).toList()
      ..sort((a, b) {
        final ca = a.createdAt ?? DateTime(2100), cb = b.createdAt ?? DateTime(2100);
        return ca.compareTo(cb);
      }),
  );

  Future<void> saveHabit(Habit h) {
    if (h.id.isEmpty) {
      return _sub(h.projectId, 'habits').add(Repository._stamp({...h.toMap(), 'log': <String, bool>{}}, created: true));
    }
    return _sub(h.projectId, 'habits').doc(h.id).update(Repository._stamp(h.toMap()));
  }

  Future<void> deleteHabit(Habit h) => _sub(h.projectId, 'habits').doc(h.id).delete();

  /// Označava naviku urađenom (ili ne) za dati dan.
  /// Označava navika za dan. Sa [uid] se mijenjaju i bodovi korisnika.
  Future<void> setHabitDone(Habit h, DateTime day, bool done, {String? uid}) {
    final b = _db.batch();
    b.update(_sub(h.projectId, 'habits').doc(h.id), {'log.${HabitLogic.key(day)}': done ? true : FieldValue.delete()});
    final was = h.log.contains(HabitLogic.key(day));
    if (uid != null && was != done) {
      final sign = done ? 1 : -1;
      b.set(_user(uid), {
        'score': {
          'points': FieldValue.increment(sign * Rewards.habitPoints),
          'days': {Rewards.dayKey(day): FieldValue.increment(sign)},
        },
      }, SetOptions(merge: true));
    }
    return b.commit();
  }

  // ---------- Sprintovi ----------

  Stream<List<Sprint>> streamSprints(String projectId) => _sub(projectId, 'sprints').snapshots().map(
    (q) => q.docs.map((d) => Sprint.fromDoc(projectId, d)).toList()..sort((a, b) => b.start.compareTo(a.start)),
  );

  Future<String> saveSprint(Sprint s) async {
    if (s.id.isEmpty) {
      final ref = await _sub(s.projectId, 'sprints').add(Repository._stamp(s.toMap(), created: true));
      return ref.id;
    }
    await _sub(s.projectId, 'sprints').doc(s.id).update(Repository._stamp(s.toMap()));
    return s.id;
  }

  Future<void> setSprintStatus(Sprint s, SprintStatus status) =>
      _sub(s.projectId, 'sprints').doc(s.id).update({'status': status.name});

  /// Zatvara sprint; nedovršeni zadaci idu u [moveTo] sprint ili u backlog.
  Future<void> closeSprint(Sprint s, List<TaskItem> unfinished, {String? moveTo}) {
    final b = _db.batch();
    b.update(_sub(s.projectId, 'sprints').doc(s.id), {'status': SprintStatus.done.name});
    for (final t in unfinished) {
      b.update(_task(s.projectId, t.id), {'sprintId': moveTo, 'updatedAt': FieldValue.serverTimestamp()});
    }
    return b.commit();
  }

  Future<void> deleteSprint(Sprint s, List<TaskItem> tasks) {
    final b = _db.batch();
    for (final t in tasks) {
      b.update(_task(s.projectId, t.id), {'sprintId': null});
    }
    b.delete(_sub(s.projectId, 'sprints').doc(s.id));
    return b.commit();
  }

  // ---------- Ciljevi ----------

  Stream<List<Goal>> streamGoals(String projectId) => _sub(projectId, 'goals').snapshots().map(
    (q) => q.docs.map((d) => Goal.fromDoc(projectId, d)).toList()
      ..sort((a, b) {
        final ta = a.targetDate ?? DateTime(2100), tb = b.targetDate ?? DateTime(2100);
        return ta.compareTo(tb);
      }),
  );

  Future<void> saveGoal(Goal g) {
    if (g.id.isEmpty) return _sub(g.projectId, 'goals').add(Repository._stamp(g.toMap(), created: true));
    return _sub(g.projectId, 'goals').doc(g.id).update(Repository._stamp(g.toMap()));
  }

  Future<void> setMilestones(Goal g, List<Milestone> items) =>
      _sub(g.projectId, 'goals').doc(g.id).update({'milestones': items.map((m) => m.toMap()).toList()});

  Future<void> setGoalAchieved(Goal g, bool achieved) =>
      _sub(g.projectId, 'goals').doc(g.id).update({'achieved': achieved});

  Future<void> deleteGoal(Goal g) => _sub(g.projectId, 'goals').doc(g.id).delete();
}

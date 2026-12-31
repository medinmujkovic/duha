part of '../repository.dart';

/// Zadaci, podzadaci i komentari.
extension TasksRepository on Repository {
  Stream<List<TaskItem>> _tasksQuery(String projectId, Query<Map<String, dynamic>> q) =>
      q.snapshots().map((s) => s.docs.map((d) => TaskItem.fromDoc(projectId, d)).toList());

  /// Otvoreni zadaci projekta (completedAt == null).
  Stream<List<TaskItem>> streamOpenTasks(String projectId) =>
      _tasksQuery(projectId, _sub(projectId, 'tasks').where('completedAt', isNull: true));

  /// Zadaci završeni od datog trenutka.
  Stream<List<TaskItem>> streamDoneSince(String projectId, DateTime from) => _tasksQuery(
    projectId,
    _sub(projectId, 'tasks').where('completedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from)),
  );

  Stream<List<TaskItem>> streamRecentDone(String projectId, {int days = 14}) =>
      streamDoneSince(projectId, DateTime.now().subtract(Duration(days: days)));

  /// Direktni podzadaci (otvoreni i završeni).
  Stream<List<TaskItem>> streamChildren(String projectId, String parentId) =>
      _tasksQuery(projectId, _sub(projectId, 'tasks').where('parentId', isEqualTo: parentId));

  Stream<List<TaskItem>> streamSprintTasks(String projectId, String sprintId) =>
      _tasksQuery(projectId, _sub(projectId, 'tasks').where('sprintId', isEqualTo: sprintId));

  Stream<TaskItem?> streamTask(String projectId, String taskId) =>
      _task(projectId, taskId).snapshots().map((d) => d.exists ? TaskItem.fromDoc(projectId, d) : null);

  Future<TaskItem?> getTask(String projectId, String taskId) async {
    final d = await _task(projectId, taskId).get();
    return d.exists ? TaskItem.fromDoc(projectId, d) : null;
  }

  void _subCount(WriteBatch b, TaskItem child, {int total = 0, int done = 0}) {
    final parent = child.parentId;
    if (parent == null || (total == 0 && done == 0)) return;
    b.update(_task(child.projectId, parent), {
      if (total != 0) 'subCount': FieldValue.increment(total),
      if (done != 0) 'subDone': FieldValue.increment(done),
    });
  }

  /// Pravi zadatak i vraća njegov ID.
  String createTask(TaskItem t, String actorName, {List<String> mentions = const []}) {
    final ref = t.id.isEmpty ? _sub(t.projectId, 'tasks').doc() : _task(t.projectId, t.id);
    final b = _db.batch();
    b.set(ref, Repository._stamp(t.toMap(), created: true));
    _count(b, t.projectId, total: 1, done: t.isDone ? 1 : 0);
    _subCount(b, t, total: 1, done: t.isDone ? 1 : 0);
    _log(
      b,
      t.projectId,
      t.createdBy,
      actorName,
      'task_created',
      ref.id,
      t.title,
      targets: {...t.assigneeIds, ...mentions}.where((id) => id != t.createdBy).toList(),
    );
    _commitLater(b);
    return ref.id;
  }

  Future<void> updateTask(TaskItem old, TaskItem t) {
    final b = _db.batch();
    b.update(
      _task(t.projectId, t.id),
      Repository._stamp({
        ...t.toMap(),
        // Kontrolna lista iz ranije verzije je već prebačena u opis.
        if (old.hasLegacyChecklist) 'checklist': FieldValue.delete(),
        // Sekcija se u ranijoj verziji zvala projectId.
        'projectId': FieldValue.delete(),
      }),
    );
    if (old.parentId != t.parentId) {
      _subCount(b, old, total: -1, done: old.isDone ? -1 : 0);
      _subCount(b, t, total: 1, done: t.isDone ? 1 : 0);
    }
    return b.commit();
  }

  /// Opis s označenom stavkom; smije ga mijenjati i učesnik zadatka.
  Future<void> setDescription(TaskItem t, String description) => _task(t.projectId, t.id).update({
    'description': description,
    if (t.hasLegacyChecklist) 'checklist': FieldValue.delete(),
    'updatedAt': FieldValue.serverTimestamp(),
  });

  /// Vrijednost jednog vlastitog polja; smije je mijenjati i učesnik zadatka.
  Future<void> setCustomValue(TaskItem t, String fieldId, Object? value) => _task(t.projectId, t.id).update({
    FieldPath(['custom', fieldId]): value,
    'updatedAt': FieldValue.serverTimestamp(),
  });

  /// Briše zadatak zajedno s njegovim podzadacima ([descendants]) i komentarima.
  Future<void> deleteTask(TaskItem t, {List<TaskItem> descendants = const []}) async {
    final all = [t, ...descendants];
    final b = _db.batch();
    for (final x in all) {
      final comments = await _task(x.projectId, x.id).collection('comments').get();
      for (final c in comments.docs) {
        b.delete(c.reference);
      }
      b.delete(_task(x.projectId, x.id));
    }
    _count(b, t.projectId, total: -all.length, done: -all.where((x) => x.isDone).length);
    _subCount(b, t, total: -1, done: t.isDone ? -1 : 0);
    await b.commit();
  }

  /// Premješta zadatak (s podzadacima) u drugi projekat. Komentari idu s njim.
  Future<void> moveTask(
    TaskItem t,
    String targetProjectId, {
    List<TaskItem> descendants = const [],
    String? sectionId,
  }) async {
    if (t.projectId == targetProjectId) return;
    final b = _db.batch();
    for (final x in [t, ...descendants]) {
      final moved = x.copyWith(
        projectId: targetProjectId,
        sectionId: x.id == t.id ? sectionId : x.sectionId,
        clearSection: x.id == t.id ? sectionId == null : true,
        clearParent: x.id == t.id,
        clearSprint: true,
        blockedBy: const [],
      );
      b.set(
        _task(targetProjectId, x.id),
        Repository._stamp({
          ...moved.toMap(),
          'subCount': x.subCount,
          'subDone': x.subDone,
          'commentCount': x.commentCount,
          'createdAt': x.createdAt == null ? FieldValue.serverTimestamp() : Timestamp.fromDate(x.createdAt!),
        }),
      );
      final comments = await _task(x.projectId, x.id).collection('comments').get();
      for (final c in comments.docs) {
        b.set(_task(targetProjectId, x.id).collection('comments').doc(c.id), c.data());
        b.delete(c.reference);
      }
      b.delete(_task(x.projectId, x.id));
    }
    final n = 1 + descendants.length;
    final doneN = [t, ...descendants].where((x) => x.isDone).length;
    _count(b, t.projectId, total: -n, done: -doneN);
    _count(b, targetProjectId, total: n, done: doneN);
    _subCount(b, t, total: -1, done: t.isDone ? -1 : 0);
    await b.commit();
  }

  /// Označava zadatak ili dio zajedničkog zadatka kao (ne)završen.
  /// Zajednički zadatak se sam zatvara kad su svi dijelovi završeni.
  /// Završen zadatak završava i svoje otvorene podzadatke ([openDescendants]).
  /// Upis ne čeka server; vraća novo stanje zadatka.
  TaskItem toggle(TaskItem t, String uid, String actorName, bool done, {List<TaskItem> openDescendants = const []}) {
    final (next, b) = _toggleBatch(t, uid, actorName, done, openDescendants);
    _commitLater(b);
    return next;
  }

  /// Isto kao [toggle], ali čeka da upis završi (widget na početnom ekranu,
  /// gdje proces može nestati odmah nakon radnje).
  Future<TaskItem> toggleNow(
    TaskItem t,
    String uid,
    String actorName,
    bool done, {
    List<TaskItem> openDescendants = const [],
  }) async {
    final (next, b) = _toggleBatch(t, uid, actorName, done, openDescendants);
    await b.commit();
    return next;
  }

  /// Otvoreni potomci zadatka, pročitani iz baze (kad stablo nije učitano).
  Future<List<TaskItem>> fetchOpenDescendants(TaskItem t) async {
    final out = <TaskItem>[];
    var level = [t];
    for (var depth = 0; depth < 20 && level.isNotEmpty; depth++) {
      final next = <TaskItem>[];
      for (final x in level) {
        final q = await _sub(x.projectId, 'tasks').where('parentId', isEqualTo: x.id).get();
        next.addAll(q.docs.map((d) => TaskItem.fromDoc(x.projectId, d)).where((c) => !c.isDone));
      }
      out.addAll(next);
      level = next;
    }
    return out;
  }

  (TaskItem, WriteBatch) _toggleBatch(
    TaskItem t,
    String uid,
    String actorName,
    bool done,
    List<TaskItem> openDescendants,
  ) {
    final now = DateTime.now();
    final next = TaskLogic.applyToggle(t, uid, done, now);
    final b = _db.batch();
    final data = <String, dynamic>{
      'status': next.status.name,
      'completedAt': next.completedAt == null ? null : Timestamp.fromDate(next.completedAt!),
      'completedBy': next.completedBy,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (t.type == TaskType.shared) data['parts.$uid'] = next.parts[uid]!.toMap();
    b.update(_task(t.projectId, t.id), data);

    final justDone = next.isDone && !t.isDone;
    final reopened = t.isDone && !next.isDone;
    // Bodovi idu onome ko je zadatak završio (ili svoj dio zajedničkog).
    final myPartDone = t.type == TaskType.shared && next.parts[uid]?.done == true && t.parts[uid]?.done != true;
    final myPartUndone = t.type == TaskType.shared && t.parts[uid]?.done == true && next.parts[uid]?.done != true;
    if ((justDone && t.type != TaskType.shared) || myPartDone) {
      _score(b, uid, Rewards.pointsFor(t), now, early: now.hour < 8);
    } else if ((reopened && t.type != TaskType.shared) || myPartUndone) {
      _score(b, uid, -Rewards.pointsFor(t), t.completedAt ?? now);
    }
    if (justDone) {
      _count(b, t.projectId, done: 1);
      _subCount(b, t, done: 1);
      for (final d in openDescendants.where((d) => !d.isDone)) {
        b.update(_task(d.projectId, d.id), {
          'status': TaskStatus.done.name,
          'completedAt': Timestamp.fromDate(now),
          'completedBy': uid,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        _count(b, t.projectId, done: 1);
        _subCount(b, d, done: 1);
      }
      final occ = TaskLogic.nextOccurrence(next, now);
      if (occ != null) {
        b.set(_task(t.projectId, occ.id), Repository._stamp(occ.toMap(), created: true));
        _count(b, t.projectId, total: 1);
        _subCount(b, occ, total: 1);
      }
    } else if (reopened) {
      _count(b, t.projectId, done: -1);
      _subCount(b, t, done: -1);
    }

    final String action;
    if (t.type == TaskType.shared) {
      action = justDone ? 'task_auto_done' : (done ? 'part_done' : 'part_undone');
    } else {
      action = done ? 'task_done' : 'task_reopened';
    }
    _log(
      b,
      t.projectId,
      uid,
      actorName,
      action,
      t.id,
      t.title,
      targets: t.type == TaskType.shared ? t.assigneeIds.where((id) => id != uid).toList() : const [],
    );
    return (next, b);
  }

  /// Mijenja brojače nagrada korisnika u istom upisu.
  void _score(WriteBatch b, String uid, int points, DateTime day, {bool early = false}) {
    final sign = points >= 0 ? 1 : -1;
    b.set(_user(uid), {
      'score': {
        'points': FieldValue.increment(points),
        'done': FieldValue.increment(sign),
        if (early) 'early': FieldValue.increment(1),
        'days': {Rewards.dayKey(day): FieldValue.increment(sign)},
      },
    }, SetOptions(merge: true));
  }

  /// Zatvara zajednički zadatak kojem su svi dijelovi završeni, a status nije
  /// ažuriran (npr. dva člana su istovremeno radila bez interneta).
  /// Transakcija garantuje da se to desi samo jednom.
  Future<void> reconcile(TaskItem t, String uid, String actorName) async {
    final ref = _task(t.projectId, t.id);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final cur = TaskItem.fromDoc(t.projectId, snap);
      if (!TaskLogic.needsReconcile(cur)) return;
      final now = DateTime.now();
      tx.update(ref, {
        'status': TaskStatus.done.name,
        'completedAt': Timestamp.fromDate(now),
        'completedBy': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _countTx(tx, t.projectId, done: 1);
      if (cur.parentId != null) {
        tx.update(_task(t.projectId, cur.parentId!), {'subDone': FieldValue.increment(1)});
      }
      final occ = TaskLogic.nextOccurrence(cur.copyWith(status: TaskStatus.done, completedAt: now), now);
      if (occ != null) {
        tx.set(_task(t.projectId, occ.id), Repository._stamp(occ.toMap(), created: true));
        _countTx(tx, t.projectId, total: 1);
      }
      tx.set(
        _sub(t.projectId, 'activity').doc(),
        _activityData(uid, actorName, 'task_auto_done', t.id, t.title, cur.assigneeIds),
      );
    });
  }

  /// Promjena statusa (Za uraditi <-> U toku).
  Future<void> setStatus(TaskItem t, TaskStatus status) =>
      _task(t.projectId, t.id).update({'status': status.name, 'updatedAt': FieldValue.serverTimestamp()});

  /// Premještanje u sekciju (ploča); smije svaki član projekta.
  Future<void> setSection(TaskItem t, String? sectionId) => _task(
    t.projectId,
    t.id,
  ).update({'sectionId': sectionId, 'projectId': FieldValue.delete(), 'updatedAt': FieldValue.serverTimestamp()});

  /// Novi datum za više zadataka odjednom (npr. sve zakašnjele na danas).
  /// Vrijeme u danu ostaje isto.
  Future<void> reschedule(Iterable<TaskItem> tasks, DateTime day) {
    final b = _db.batch();
    for (final t in tasks) {
      final due = t.dueDate;
      if (due == null) continue;
      final next = DateTime(day.year, day.month, day.day, due.hour, due.minute);
      final end = t.endDate;
      b.update(_task(t.projectId, t.id), {
        'dueDate': Timestamp.fromDate(next),
        if (end != null) 'endDate': Timestamp.fromDate(end.add(next.difference(due))),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return b.commit();
  }

  /// Dodjela zadataka sprintu (null = vraćanje u backlog).
  Future<void> setSprint(String projectId, Iterable<String> taskIds, String? sprintId) {
    final b = _db.batch();
    for (final id in taskIds) {
      b.update(_task(projectId, id), {'sprintId': sprintId, 'updatedAt': FieldValue.serverTimestamp()});
    }
    return b.commit();
  }

  /// Dodaje minute fokusiranog rada na zadatak.
  /// Sa [uid] se minute broje i u nagrade korisnika.
  Future<void> addFocus(TaskItem t, int minutes, {String? uid}) {
    final b = _db.batch();
    b.update(_task(t.projectId, t.id), {
      'focusMinutes': FieldValue.increment(minutes),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (uid != null) {
      b.set(_user(uid), {
        'score': {
          'focus': FieldValue.increment(minutes),
          'points': FieldValue.increment((minutes ~/ 25) * Rewards.focusPointsPer25),
        },
      }, SetOptions(merge: true));
    }
    return b.commit();
  }

  /// Završeni zadaci od [from] (za statistiku).
  Future<List<TaskItem>> doneSince(String projectId, DateTime from) async {
    final q = await _sub(
      projectId,
      'tasks',
    ).where('completedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from)).get();
    return q.docs.map((d) => TaskItem.fromDoc(projectId, d)).toList();
  }

  Future<List<TaskItem>> allTasks(String projectId) async {
    final q = await _sub(projectId, 'tasks').get();
    return q.docs.map((d) => TaskItem.fromDoc(projectId, d)).toList();
  }

  // ---------- Komentari ----------

  Stream<List<Comment>> streamComments(String projectId, String taskId) => _task(
    projectId,
    taskId,
  ).collection('comments').orderBy('createdAt').snapshots().map((q) => q.docs.map(Comment.fromDoc).toList());

  Future<void> addComment(TaskItem t, String uid, String name, String text, {List<String> mentions = const []}) {
    final b = _db.batch();
    b.set(_task(t.projectId, t.id).collection('comments').doc(), {
      'authorId': uid,
      'authorName': name,
      'text': text,
      'mentions': mentions,
      'createdAt': FieldValue.serverTimestamp(),
    });
    b.update(_task(t.projectId, t.id), {'commentCount': FieldValue.increment(1)});
    _log(b, t.projectId, uid, name, mentions.isEmpty ? 'comment' : 'mention', t.id, t.title, targets: mentions);
    return b.commit();
  }

  /// Ispravka vlastitog komentara.
  Future<void> editComment(TaskItem t, String commentId, String text) => _task(
    t.projectId,
    t.id,
  ).collection('comments').doc(commentId).update({'text': text, 'editedAt': FieldValue.serverTimestamp()});

  Future<void> deleteComment(TaskItem t, String commentId) {
    final b = _db.batch();
    b.delete(_task(t.projectId, t.id).collection('comments').doc(commentId));
    b.update(_task(t.projectId, t.id), {'commentCount': FieldValue.increment(-1)});
    return b.commit();
  }
}

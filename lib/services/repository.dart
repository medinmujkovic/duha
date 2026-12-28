import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../logic/habit_logic.dart';
import '../logic/task_logic.dart';
import '../models/habit.dart';
import '../models/message.dart';
import '../models/space.dart';
import '../models/sprint.dart';
import '../models/task.dart';

/// Sav pristup bazi (Cloud Firestore).
///
/// Struktura:
///   users/{uid}
///   inviteCodes/{code}                         -> { spaceId }
///   spaces/{spaceId}                           lični prostor ili grupa
///   spaces/{spaceId}/projects/{id}             (+ /messages/{id} chat projekta)
///   spaces/{spaceId}/tasks/{id}                (+ /comments/{id})
///   spaces/{spaceId}/habits/{id}
///   spaces/{spaceId}/sprints/{id}
///   spaces/{spaceId}/goals/{id}
///   spaces/{spaceId}/messages/{id}             chat grupe
///   spaces/{spaceId}/activity/{id}
///
/// Upisi ne čekaju server: Firestore ih odmah upiše u lokalnu kopiju i
/// sinhronizuje kad se veza vrati.
class Repository {
  Repository([FirebaseFirestore? db]) : _dbOverride = db;

  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _spaces => _db.collection('spaces');
  DocumentReference<Map<String, dynamic>> _space(String id) => _spaces.doc(id);
  CollectionReference<Map<String, dynamic>> _sub(String spaceId, String name) =>
      _space(spaceId).collection(name);
  DocumentReference<Map<String, dynamic>> _task(String spaceId, String id) =>
      _sub(spaceId, 'tasks').doc(id);
  DocumentReference<Map<String, dynamic>> _project(String spaceId, String id) =>
      _sub(spaceId, 'projects').doc(id);

  static String personalSpaceId(String uid) => 'p_$uid';

  static const _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static String newInviteCode() {
    final r = Random.secure();
    return List.generate(6, (_) => _codeChars[r.nextInt(_codeChars.length)]).join();
  }

  static Map<String, dynamic> _ts(Map<String, dynamic> data, {bool created = false}) => {
        ...data,
        if (created) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  // ======================= Korisnik =======================

  /// Pri prvoj prijavi pravi profil i lični prostor.
  Future<void> ensureUser({
    required String uid,
    required String? email,
    required String name,
    required String personalName,
  }) async {
    final userRef = _db.collection('users').doc(uid);
    final snap = await userRef.get();
    if (snap.exists) return;
    final batch = _db.batch();
    batch.set(_space(personalSpaceId(uid)), {
      'name': personalName,
      'type': 'personal',
      'ownerId': uid,
      'memberIds': [uid],
      'roles': {uid: 'owner'},
      'memberNames': {uid: name},
      'inviteCode': null,
      'color': 0xFF0E7C66,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(userRef, {
      'displayName': name,
      'email': email,
      'personalSpaceId': personalSpaceId(uid),
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Mijenja ime koje drugi vide, u profilu i u svim prostorima.
  Future<void> updateDisplayName(String uid, String name, List<Space> spaces) {
    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {'displayName': name}, SetOptions(merge: true));
    for (final s in spaces) {
      batch.update(_space(s.id), {'memberNames.$uid': name});
    }
    return batch.commit();
  }

  // ======================= Prostori i grupe =======================

  Stream<List<Space>> streamMySpaces(String uid) => _spaces
      .where('memberIds', arrayContains: uid)
      .snapshots(includeMetadataChanges: true)
      .map((q) => q.docs.map(Space.fromDoc).toList()
        ..sort((a, b) {
          if (a.isPersonal != b.isPersonal) return a.isPersonal ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        }));

  Stream<Space?> streamSpace(String id) =>
      _space(id).snapshots().map((d) => d.exists ? Space.fromDoc(d) : null);

  Future<String> createGroup(String name, String uid, String memberName, {int? color}) async {
    final ref = _spaces.doc();
    final code = newInviteCode();
    final batch = _db.batch();
    batch.set(ref, {
      'name': name,
      'type': 'group',
      'ownerId': uid,
      'memberIds': [uid],
      'roles': {uid: 'owner'},
      'memberNames': {uid: memberName},
      'inviteCode': code,
      'color': color ?? 0xFF3949AB,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('inviteCodes').doc(code), {'spaceId': ref.id, 'createdBy': uid});
    await batch.commit();
    return ref.id;
  }

  /// Pridruživanje grupi preko koda. Vraća naziv grupe.
  /// Baca [JoinException] s kodom 'notFound' ili 'alreadyMember'.
  Future<String> joinByCode(String rawCode, String uid, String memberName) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) throw JoinException('notFound');
    final inv = await _db.collection('inviteCodes').doc(code).get();
    final spaceId = inv.data()?['spaceId'] as String?;
    if (!inv.exists || spaceId == null) throw JoinException('notFound');
    try {
      await _space(spaceId).update({
        'memberIds': FieldValue.arrayUnion([uid]),
        'roles.$uid': 'member',
        'memberNames.$uid': memberName,
        'lastJoinCode': code,
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        // Član može pročitati grupu, ne-član ne može.
        var member = false;
        try {
          final s = await _space(spaceId).get();
          member = (s.data()?['memberIds'] as List?)?.contains(uid) == true;
        } catch (_) {
          member = false;
        }
        throw JoinException(member ? 'alreadyMember' : 'notFound');
      }
      rethrow;
    }
    final s = await _space(spaceId).get();
    await logActivity(spaceId, uid, memberName, 'member_joined');
    return (s.data()?['name'] ?? '').toString();
  }

  Future<void> regenerateInviteCode(Space space, String uid) {
    final code = newInviteCode();
    final batch = _db.batch();
    final old = space.inviteCode;
    if (old != null) batch.delete(_db.collection('inviteCodes').doc(old));
    batch.set(_db.collection('inviteCodes').doc(code), {'spaceId': space.id, 'createdBy': uid});
    batch.update(_space(space.id), {'inviteCode': code});
    return batch.commit();
  }

  Future<void> updateSpace(String spaceId, {String? name, int? color}) => _space(spaceId).update({
        'name': ?name,
        'color': ?color,
      });

  Future<void> setRole(String spaceId, String uid, MemberRole role) =>
      _space(spaceId).update({'roles.$uid': role.name});

  /// Prenos vlasništva: novi vlasnik dobija ulogu owner, stari postaje admin.
  Future<void> transferOwnership(Space space, String newOwnerId) => _space(space.id).update({
        'ownerId': newOwnerId,
        'roles.$newOwnerId': 'owner',
        'roles.${space.ownerId}': 'admin',
      });

  /// Upravitelj grupe dodaje kontakt direktno (bez koda).
  Future<void> addMember(String spaceId, String uid, String name) => _space(spaceId).update({
        'memberIds': FieldValue.arrayUnion([uid]),
        'roles.$uid': MemberRole.member.name,
        'memberNames.$uid': name,
      });

  Future<void> removeMember(String spaceId, String uid) => _space(spaceId).update({
        'memberIds': FieldValue.arrayRemove([uid]),
        'roles.$uid': FieldValue.delete(),
        'memberNames.$uid': FieldValue.delete(),
      });

  Future<void> leaveSpace(Space space, String uid, String name) async {
    await logActivity(space.id, uid, name, 'member_left');
    await removeMember(space.id, uid);
  }

  /// Briše grupu sa svim sadržajem (samo vlasnik).
  Future<void> deleteSpace(Space space) async {
    Future<void> wipe(Query<Map<String, dynamic>> q) async {
      while (true) {
        final snap = await q.limit(200).get();
        if (snap.docs.isEmpty) return;
        final b = _db.batch();
        for (final d in snap.docs) {
          b.delete(d.reference);
        }
        await b.commit();
      }
    }

    final tasks = await _sub(space.id, 'tasks').get();
    for (final t in tasks.docs) {
      await wipe(t.reference.collection('comments'));
    }
    final projects = await _sub(space.id, 'projects').get();
    for (final p in projects.docs) {
      await wipe(p.reference.collection('messages'));
    }
    for (final name in ['tasks', 'projects', 'habits', 'sprints', 'goals', 'messages', 'activity']) {
      await wipe(_sub(space.id, name));
    }
    final b = _db.batch();
    if (space.inviteCode != null) b.delete(_db.collection('inviteCodes').doc(space.inviteCode));
    b.delete(_space(space.id));
    await b.commit();
  }

  // ======================= Projekti =======================

  Stream<List<Project>> streamProjects(String spaceId) =>
      _sub(spaceId, 'projects').snapshots().map((q) => q.docs
          .map((d) => Project.fromDoc(spaceId, d))
          .where((p) => !p.archived)
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  Future<String> addProject(String spaceId, String name, String uid,
      {String description = '', int color = 0xFF5C6BC0}) async {
    final ref = _sub(spaceId, 'projects').doc();
    await ref.set({
      'name': name,
      'description': description,
      'color': color,
      'archived': false,
      'createdBy': uid,
      'taskCount': 0,
      'doneCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> updateProject(String spaceId, String projectId,
          {String? name, String? description, int? color}) =>
      _project(spaceId, projectId).update({
        'name': ?name,
        'description': ?description,
        'color': ?color,
      });

  Future<void> deleteProject(String spaceId, String projectId) async {
    final tasks = await _sub(spaceId, 'tasks').where('projectId', isEqualTo: projectId).get();
    final b = _db.batch();
    for (final t in tasks.docs) {
      b.update(t.reference, {'projectId': null});
    }
    b.delete(_project(spaceId, projectId));
    await b.commit();
  }

  /// Brojači zadataka projekta (ukupno i završeno).
  void _count(WriteBatch b, String spaceId, String? projectId, {int total = 0, int done = 0}) {
    if (projectId == null || (total == 0 && done == 0)) return;
    b.update(_project(spaceId, projectId), {
      if (total != 0) 'taskCount': FieldValue.increment(total),
      if (done != 0) 'doneCount': FieldValue.increment(done),
    });
  }

  void _countTx(Transaction tx, String spaceId, String? projectId, {int total = 0, int done = 0}) {
    if (projectId == null || (total == 0 && done == 0)) return;
    tx.update(_project(spaceId, projectId), {
      if (total != 0) 'taskCount': FieldValue.increment(total),
      if (done != 0) 'doneCount': FieldValue.increment(done),
    });
  }

  // ======================= Zadaci =======================

  Stream<List<TaskItem>> _tasksQuery(String spaceId, Query<Map<String, dynamic>> q) =>
      q.snapshots().map((s) => s.docs.map((d) => TaskItem.fromDoc(spaceId, d)).toList());

  /// Otvoreni zadaci prostora (completedAt == null).
  Stream<List<TaskItem>> streamOpenTasks(String spaceId) =>
      _tasksQuery(spaceId, _sub(spaceId, 'tasks').where('completedAt', isNull: true));

  /// Zadaci završeni od datog trenutka.
  Stream<List<TaskItem>> streamDoneSince(String spaceId, DateTime from) => _tasksQuery(
      spaceId,
      _sub(spaceId, 'tasks')
          .where('completedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from)));

  Stream<List<TaskItem>> streamRecentDone(String spaceId, {int days = 14}) =>
      streamDoneSince(spaceId, DateTime.now().subtract(Duration(days: days)));

  Stream<List<TaskItem>> streamProjectTasks(String spaceId, String projectId) => _tasksQuery(
      spaceId, _sub(spaceId, 'tasks').where('projectId', isEqualTo: projectId));

  Stream<List<TaskItem>> streamSprintTasks(String spaceId, String sprintId) => _tasksQuery(
      spaceId, _sub(spaceId, 'tasks').where('sprintId', isEqualTo: sprintId));

  Stream<TaskItem?> streamTask(String spaceId, String taskId) => _task(spaceId, taskId)
      .snapshots()
      .map((d) => d.exists ? TaskItem.fromDoc(spaceId, d) : null);

  /// Pravi zadatak i vraća njegov ID.
  String createTask(TaskItem t, String actorName, {List<String> mentions = const []}) {
    final ref = t.id.isEmpty ? _sub(t.spaceId, 'tasks').doc() : _task(t.spaceId, t.id);
    final b = _db.batch();
    b.set(ref, _ts(t.toMap(), created: true));
    _count(b, t.spaceId, t.projectId, total: 1);
    _log(b, t.spaceId, t.createdBy, actorName, 'task_created', ref.id, t.title,
        targets: {...t.assigneeIds, ...mentions}.where((id) => id != t.createdBy).toList());
    _commitLater(b);
    return ref.id;
  }

  Future<void> updateTask(TaskItem old, TaskItem t) {
    final b = _db.batch();
    b.update(_task(t.spaceId, t.id), _ts(t.toMap()));
    if (old.projectId != t.projectId) {
      _count(b, t.spaceId, old.projectId, total: -1, done: old.isDone ? -1 : 0);
      _count(b, t.spaceId, t.projectId, total: 1, done: t.isDone ? 1 : 0);
    }
    return b.commit();
  }

  Future<void> deleteTask(TaskItem t) async {
    final comments = await _task(t.spaceId, t.id).collection('comments').get();
    final b = _db.batch();
    for (final c in comments.docs) {
      b.delete(c.reference);
    }
    b.delete(_task(t.spaceId, t.id));
    _count(b, t.spaceId, t.projectId, total: -1, done: t.isDone ? -1 : 0);
    await b.commit();
  }

  /// Označava zadatak ili dio zajedničkog zadatka kao (ne)završen.
  /// Zajednički zadatak se sam zatvara kad su svi dijelovi završeni.
  /// Vraća novo stanje zadatka.
  TaskItem toggle(TaskItem t, String uid, String actorName, bool done) {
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
    b.update(_task(t.spaceId, t.id), data);

    final justDone = next.isDone && !t.isDone;
    final reopened = t.isDone && !next.isDone;
    if (justDone) {
      _count(b, t.spaceId, t.projectId, done: 1);
      final occ = TaskLogic.nextOccurrence(next, now);
      if (occ != null) {
        b.set(_task(t.spaceId, occ.id), _ts(occ.toMap(), created: true));
        _count(b, t.spaceId, t.projectId, total: 1);
      }
    } else if (reopened) {
      _count(b, t.spaceId, t.projectId, done: -1);
    }

    final String action;
    if (t.type == TaskType.shared) {
      action = justDone ? 'task_auto_done' : (done ? 'part_done' : 'part_undone');
    } else {
      action = done ? 'task_done' : 'task_reopened';
    }
    _log(b, t.spaceId, uid, actorName, action, t.id, t.title,
        targets: t.type == TaskType.shared
            ? t.assigneeIds.where((id) => id != uid).toList()
            : const []);
    _commitLater(b);
    return next;
  }

  /// Zatvara zajednički zadatak kojem su svi dijelovi završeni, a status nije
  /// ažuriran (npr. dva člana su istovremeno radila bez interneta).
  /// Transakcija garantuje da se to desi samo jednom.
  Future<void> reconcile(TaskItem t, String uid, String actorName) async {
    final ref = _task(t.spaceId, t.id);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final cur = TaskItem.fromDoc(t.spaceId, snap);
      if (!TaskLogic.needsReconcile(cur)) return;
      final now = DateTime.now();
      tx.update(ref, {
        'status': TaskStatus.done.name,
        'completedAt': Timestamp.fromDate(now),
        'completedBy': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _countTx(tx, t.spaceId, cur.projectId, done: 1);
      final occ = TaskLogic.nextOccurrence(
          cur.copyWith(status: TaskStatus.done, completedAt: now), now);
      if (occ != null) {
        tx.set(_task(t.spaceId, occ.id), _ts(occ.toMap(), created: true));
        _countTx(tx, t.spaceId, cur.projectId, total: 1);
      }
      tx.set(_sub(t.spaceId, 'activity').doc(),
          _activityData(uid, actorName, 'task_auto_done', t.id, t.title, cur.assigneeIds));
    });
  }

  /// Promjena statusa na tabli (Za uraditi <-> U toku).
  Future<void> setStatus(TaskItem t, TaskStatus status) =>
      _task(t.spaceId, t.id).update({'status': status.name, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> setChecklist(TaskItem t, List<ChecklistItem> items) => _task(t.spaceId, t.id).update({
        'checklist': items.map((c) => c.toMap()).toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  /// Dodjela zadataka sprintu (null = vraćanje u backlog).
  Future<void> setSprint(String spaceId, Iterable<String> taskIds, String? sprintId) {
    final b = _db.batch();
    for (final id in taskIds) {
      b.update(_task(spaceId, id), {'sprintId': sprintId, 'updatedAt': FieldValue.serverTimestamp()});
    }
    return b.commit();
  }

  // ======================= Komentari =======================

  Stream<List<Comment>> streamComments(String spaceId, String taskId) => _task(spaceId, taskId)
      .collection('comments')
      .orderBy('createdAt')
      .snapshots()
      .map((q) => q.docs.map(Comment.fromDoc).toList());

  Future<void> addComment(TaskItem t, String uid, String name, String text,
      {List<String> mentions = const []}) {
    final b = _db.batch();
    b.set(_task(t.spaceId, t.id).collection('comments').doc(), {
      'authorId': uid,
      'authorName': name,
      'text': text,
      'mentions': mentions,
      'createdAt': FieldValue.serverTimestamp(),
    });
    b.update(_task(t.spaceId, t.id), {'commentCount': FieldValue.increment(1)});
    _log(b, t.spaceId, uid, name, mentions.isEmpty ? 'comment' : 'mention', t.id, t.title,
        targets: mentions);
    return b.commit();
  }

  Future<void> deleteComment(TaskItem t, String commentId) {
    final b = _db.batch();
    b.delete(_task(t.spaceId, t.id).collection('comments').doc(commentId));
    b.update(_task(t.spaceId, t.id), {'commentCount': FieldValue.increment(-1)});
    return b.commit();
  }

  // ======================= Navike =======================

  Stream<List<Habit>> streamHabits(String spaceId) =>
      _sub(spaceId, 'habits').snapshots().map((q) => q.docs
          .map((d) => Habit.fromDoc(spaceId, d))
          .where((h) => !h.archived)
          .toList()
        ..sort((a, b) {
          final ca = a.createdAt ?? DateTime(2100), cb = b.createdAt ?? DateTime(2100);
          return ca.compareTo(cb);
        }));

  Future<void> saveHabit(Habit h) {
    if (h.id.isEmpty) {
      return _sub(h.spaceId, 'habits').add(_ts({...h.toMap(), 'log': <String, bool>{}}, created: true));
    }
    return _sub(h.spaceId, 'habits').doc(h.id).update(_ts(h.toMap()));
  }

  Future<void> deleteHabit(Habit h) => _sub(h.spaceId, 'habits').doc(h.id).delete();

  /// Označava navigu urađenom (ili ne) za dati dan.
  Future<void> setHabitDone(Habit h, DateTime day, bool done) =>
      _sub(h.spaceId, 'habits').doc(h.id).update({
        'log.${HabitLogic.key(day)}': done ? true : FieldValue.delete(),
      });

  // ======================= Sprintovi =======================

  Stream<List<Sprint>> streamSprints(String spaceId) =>
      _sub(spaceId, 'sprints').snapshots().map((q) => q.docs
          .map((d) => Sprint.fromDoc(spaceId, d))
          .toList()
        ..sort((a, b) => b.start.compareTo(a.start)));

  Future<String> saveSprint(Sprint s) async {
    if (s.id.isEmpty) {
      final ref = await _sub(s.spaceId, 'sprints').add(_ts(s.toMap(), created: true));
      return ref.id;
    }
    await _sub(s.spaceId, 'sprints').doc(s.id).update(_ts(s.toMap()));
    return s.id;
  }

  Future<void> setSprintStatus(Sprint s, SprintStatus status) =>
      _sub(s.spaceId, 'sprints').doc(s.id).update({'status': status.name});

  /// Zatvara sprint; nedovršeni zadaci idu u [moveTo] sprint ili u backlog.
  Future<void> closeSprint(Sprint s, List<TaskItem> unfinished, {String? moveTo}) {
    final b = _db.batch();
    b.update(_sub(s.spaceId, 'sprints').doc(s.id), {'status': SprintStatus.done.name});
    for (final t in unfinished) {
      b.update(_task(s.spaceId, t.id), {'sprintId': moveTo, 'updatedAt': FieldValue.serverTimestamp()});
    }
    return b.commit();
  }

  Future<void> deleteSprint(Sprint s, List<TaskItem> tasks) {
    final b = _db.batch();
    for (final t in tasks) {
      b.update(_task(s.spaceId, t.id), {'sprintId': null});
    }
    b.delete(_sub(s.spaceId, 'sprints').doc(s.id));
    return b.commit();
  }

  // ======================= Ciljevi =======================

  Stream<List<Goal>> streamGoals(String spaceId) =>
      _sub(spaceId, 'goals').snapshots().map((q) => q.docs
          .map((d) => Goal.fromDoc(spaceId, d))
          .toList()
        ..sort((a, b) {
          final ta = a.targetDate ?? DateTime(2100), tb = b.targetDate ?? DateTime(2100);
          return ta.compareTo(tb);
        }));

  Future<void> saveGoal(Goal g) {
    if (g.id.isEmpty) return _sub(g.spaceId, 'goals').add(_ts(g.toMap(), created: true));
    return _sub(g.spaceId, 'goals').doc(g.id).update(_ts(g.toMap()));
  }

  Future<void> setMilestones(Goal g, List<Milestone> items) => _sub(g.spaceId, 'goals')
      .doc(g.id)
      .update({'milestones': items.map((m) => m.toMap()).toList()});

  Future<void> setGoalAchieved(Goal g, bool achieved) =>
      _sub(g.spaceId, 'goals').doc(g.id).update({'achieved': achieved});

  Future<void> deleteGoal(Goal g) => _sub(g.spaceId, 'goals').doc(g.id).delete();

  // ======================= Chat =======================

  CollectionReference<Map<String, dynamic>> _messages(String spaceId, String? projectId) =>
      projectId == null
          ? _sub(spaceId, 'messages')
          : _project(spaceId, projectId).collection('messages');

  Stream<List<Message>> streamMessages(String spaceId, {String? projectId, int limit = 200}) =>
      _messages(spaceId, projectId)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((q) => q.docs.map(Message.fromDoc).toList());

  Future<void> sendMessage(String spaceId, String uid, String name, String text,
      {String? projectId, String? projectName, List<String> mentions = const [], Message? replyTo}) {
    final b = _db.batch();
    b.set(_messages(spaceId, projectId).doc(), {
      'authorId': uid,
      'authorName': name,
      'text': text,
      'mentions': mentions,
      'createdAt': FieldValue.serverTimestamp(),
      if (replyTo != null)
        'replyTo': {
          'id': replyTo.id,
          'author': replyTo.authorName,
          'text': replyTo.text.length > 140 ? '${replyTo.text.substring(0, 140)}…' : replyTo.text,
        },
    });
    if (mentions.isNotEmpty) {
      _log(b, spaceId, uid, name, 'mention_chat', null, projectName, targets: mentions);
    }
    return b.commit();
  }

  Future<void> deleteMessage(String spaceId, String messageId, {String? projectId}) =>
      _messages(spaceId, projectId).doc(messageId).delete();

  /// Dodaje ili uklanja vlastitu reakciju na poruku.
  Future<void> toggleReaction(String spaceId, Message m, String emoji, String uid, {String? projectId}) {
    final mine = m.reactions[emoji]?.contains(uid) ?? false;
    return _messages(spaceId, projectId).doc(m.id).update({
      'reactions.$emoji': mine ? FieldValue.arrayRemove([uid]) : FieldValue.arrayUnion([uid]),
    });
  }

  /// Zadnjih [limit] poruka, za pretragu.
  Future<List<Message>> recentMessages(String spaceId, {String? projectId, int limit = 300}) async {
    final q = await _messages(spaceId, projectId).orderBy('createdAt', descending: true).limit(limit).get();
    return q.docs.map(Message.fromDoc).toList();
  }

  // ======================= Profil: plan dana, šabloni =======================

  Stream<Map<String, dynamic>> streamProfile(String uid) =>
      _db.collection('users').doc(uid).snapshots().map((d) => d.data() ?? const {});

  /// Plan dana: zadaci (u obliku "prostor/zadatak") izabrani za dan [dayKey].
  Future<void> setMyDay(String uid, String dayKey, List<String> taskKeys) =>
      _db.collection('users').doc(uid).set({
        'myDay': {'date': dayKey, 'tasks': taskKeys},
      }, SetOptions(merge: true));

  /// Dodaje minute fokusiranog rada na zadatak.
  Future<void> addFocus(TaskItem t, int minutes) => _task(t.spaceId, t.id).update({
        'focusMinutes': FieldValue.increment(minutes),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  /// Završeni zadaci od [from] (za statistiku), iz svih prostora.
  Future<List<TaskItem>> doneSince(String spaceId, DateTime from) async {
    final q = await _sub(spaceId, 'tasks')
        .where('completedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
        .get();
    return q.docs.map((d) => TaskItem.fromDoc(spaceId, d)).toList();
  }

  Future<List<TaskItem>> projectTasks(String spaceId, String projectId) async {
    final q = await _sub(spaceId, 'tasks').where('projectId', isEqualTo: projectId).get();
    return q.docs.map((d) => TaskItem.fromDoc(spaceId, d)).toList();
  }

  Stream<List<Map<String, dynamic>>> streamTemplates(String uid) => _db
      .collection('users')
      .doc(uid)
      .collection('templates')
      .snapshots()
      .map((q) => [for (final d in q.docs) {...d.data(), 'id': d.id}]);

  Future<void> saveTemplate(String uid, String name, List<Map<String, dynamic>> tasks) =>
      _db.collection('users').doc(uid).collection('templates').add({
        'name': name,
        'tasks': tasks,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Future<void> deleteTemplate(String uid, String id) =>
      _db.collection('users').doc(uid).collection('templates').doc(id).delete();

  /// Novi projekat iz šablona: projekat i svi zadaci u jednom upisu.
  /// Zadatak u šablonu: {'title', 'offsetDays' (rok u danima od danas, ili null), 'priority'}.
  Future<String> projectFromTemplate(String spaceId, String uid, String actorName, String name,
      List<Map<String, dynamic>> tasks, {int color = 0xFF5C6BC0, DateTime? start}) async {
    final ref = _sub(spaceId, 'projects').doc();
    final b = _db.batch();
    b.set(ref, {
      'name': name,
      'description': '',
      'color': color,
      'archived': false,
      'createdBy': uid,
      'taskCount': tasks.length,
      'doneCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final base = start ?? DateTime.now();
    for (final t in tasks) {
      final off = (t['offsetDays'] as num?)?.toInt();
      final task = TaskItem(
        id: '',
        spaceId: spaceId,
        projectId: ref.id,
        title: (t['title'] ?? '').toString(),
        priority: (t['priority'] as num?)?.toInt() ?? 1,
        dueDate: off == null ? null : DateTime(base.year, base.month, base.day + off),
        assigneeIds: [uid],
        createdBy: uid,
      );
      b.set(_sub(spaceId, 'tasks').doc(), _ts(task.toMap(), created: true));
    }
    await b.commit();
    return ref.id;
  }

  // ======================= Aktivnost =======================

  Stream<List<Activity>> streamActivity(String spaceId, {int limit = 50}) => _sub(spaceId, 'activity')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((q) => q.docs.map(Activity.fromDoc).toList());

  Future<void> logActivity(String spaceId, String uid, String name, String action,
          {String? taskId, String? taskTitle}) =>
      _sub(spaceId, 'activity').add(_activityData(uid, name, action, taskId, taskTitle, const []));

  Map<String, dynamic> _activityData(String uid, String name, String action, String? taskId,
          String? taskTitle, List<String> targets) =>
      {
        'actorId': uid,
        'actorName': name,
        'action': action,
        'taskId': taskId,
        'taskTitle': taskTitle,
        'targetIds': targets,
        'createdAt': FieldValue.serverTimestamp(),
      };

  void _log(WriteBatch b, String spaceId, String uid, String name, String action, String? taskId,
      String? taskTitle, {List<String> targets = const []}) {
    // U ličnom prostoru aktivnost se ne bilježi.
    if (spaceId == personalSpaceId(uid)) return;
    b.set(_sub(spaceId, 'activity').doc(), _activityData(uid, name, action, taskId, taskTitle, targets));
  }

  /// Upis koji ne čeka server (radi i bez interneta); greške se prijavljuju
  /// preko [onWriteError].
  void _commitLater(WriteBatch b) {
    b.commit().catchError((Object e) => onWriteError?.call(e));
  }

  /// Poziva se kad server odbije upis koji nije čekan.
  void Function(Object error)? onWriteError;
}

class JoinException implements Exception {
  JoinException(this.code);
  final String code;
  @override
  String toString() => 'JoinException($code)';
}

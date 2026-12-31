part of '../repository.dart';

/// Korisnik, projekti, članovi, pozivnice, sekcije i vlastita polja.
extension ProjectsRepository on Repository {
  /// Pri prvoj prijavi pravi profil i Inbox.
  Future<void> ensureUser({
    required String uid,
    required String? email,
    required String name,
    required String inboxName,
  }) async {
    final userRef = _user(uid);
    final snap = await userRef.get();
    if (snap.exists) return;
    final batch = _db.batch();
    batch.set(_project(Repository.inboxId(uid)), {
      'name': inboxName,
      'type': 'personal',
      'emoji': '',
      'ownerId': uid,
      'memberIds': [uid],
      'roles': {uid: 'owner'},
      'memberNames': {uid: name},
      'inviteCode': null,
      'color': Project.defaultColor,
      'sections': <Map<String, dynamic>>[],
      'taskCount': 0,
      'doneCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(userRef, {
      'displayName': name,
      'email': email,
      'personalSpaceId': Repository.inboxId(uid),
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Mijenja ime koje drugi vide, u profilu i u svim projektima.
  Future<void> updateDisplayName(String uid, String name, List<Project> projects) {
    final batch = _db.batch();
    batch.set(_user(uid), {'displayName': name}, SetOptions(merge: true));
    for (final p in projects) {
      batch.update(_project(p.id), {'memberNames.$uid': name});
    }
    return batch.commit();
  }

  Stream<List<Project>> streamMyProjects(String uid) => _projects
      .where('memberIds', arrayContains: uid)
      .snapshots(includeMetadataChanges: true)
      .map(
        (q) => q.docs.map(Project.fromDoc).toList()
          ..sort((a, b) {
            if (a.isInbox != b.isInbox) return a.isInbox ? -1 : 1;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }),
      );

  /// Pravi novi projekat (s kodom za pozivanje) i vraća njegov ID.
  /// [tasks] su zadaci koji se upisuju zajedno s projektom (šablon).
  Future<String> createProject({
    required String name,
    required String uid,
    required String memberName,
    String emoji = '',
    int color = Project.defaultColor,
    List<String> sections = const [],
    List<TaskItem> tasks = const [],
    bool wait = true,
    void Function(List<TaskItem> created)? onTasks,
  }) async {
    final ref = _projects.doc();
    final code = Repository.newInviteCode();
    final sectionIds = {for (final s in sections) s: Repository.newLocalId()};
    final batch = _db.batch();
    batch.set(ref, {
      'name': name,
      'type': 'group',
      'emoji': emoji,
      'ownerId': uid,
      'memberIds': [uid],
      'roles': {uid: 'owner'},
      'memberNames': {uid: memberName},
      'inviteCode': code,
      'color': color,
      'sections': [for (final e in sectionIds.entries) Section(id: e.value, name: e.key).toMap()],
      'fields': <Map<String, dynamic>>[],
      'taskCount': tasks.length,
      'doneCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('inviteCodes').doc(code), {'spaceId': ref.id, 'createdBy': uid});
    final created = <TaskItem>[];
    for (final t in tasks) {
      // Šablon navodi sekciju po nazivu; ovdje dobija pravi ID.
      final section = sectionIds[t.sectionId];
      final doc = _sub(ref.id, 'tasks').doc();
      final item = t.copyWith(id: doc.id, projectId: ref.id, sectionId: section, clearSection: section == null);
      created.add(item);
      batch.set(doc, Repository._stamp(item.toMap(), created: true));
    }
    onTasks?.call(created);
    // Bez čekanja: projekat se odmah vidi, a greška servera ide u onWriteError.
    wait ? await batch.commit() : _commitLater(batch);
    return ref.id;
  }

  /// Pridruživanje projektu preko koda. Vraća naziv projekta.
  /// Baca [JoinException] s kodom 'notFound' ili 'alreadyMember'.
  Future<String> joinByCode(String rawCode, String uid, String memberName) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) throw JoinException('notFound');
    final inv = await _db.collection('inviteCodes').doc(code).get();
    final projectId = inv.data()?['spaceId'] as String?;
    if (!inv.exists || projectId == null) throw JoinException('notFound');
    try {
      await _project(projectId).update({
        'memberIds': FieldValue.arrayUnion([uid]),
        'roles.$uid': 'member',
        'memberNames.$uid': memberName,
        'lastJoinCode': code,
      });
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      // Član može pročitati projekat, ne-član ne može.
      var member = false;
      try {
        final s = await _project(projectId).get();
        member = (s.data()?['memberIds'] as List?)?.contains(uid) == true;
      } on FirebaseException {
        member = false;
      }
      throw JoinException(member ? 'alreadyMember' : 'notFound');
    }
    final s = await _project(projectId).get();
    await logActivity(projectId, uid, memberName, 'member_joined');
    return (s.data()?['name'] ?? '').toString();
  }

  /// Novi kod za pozivanje; stari prestaje važiti. Projekat iz ranije
  /// verzije koji nema kod dobija ga ovdje.
  Future<String> regenerateInviteCode(Project p, String uid) async {
    final code = Repository.newInviteCode();
    final batch = _db.batch();
    final old = p.inviteCode;
    if (old != null) batch.delete(_db.collection('inviteCodes').doc(old));
    batch.set(_db.collection('inviteCodes').doc(code), {'spaceId': p.id, 'createdBy': uid});
    batch.update(_project(p.id), {'inviteCode': code});
    await batch.commit();
    return code;
  }

  Future<void> updateProject(String projectId, {String? name, String? emoji, int? color}) =>
      _project(projectId).update({'name': ?name, 'emoji': ?emoji, 'color': ?color});

  Future<void> setRole(String projectId, String uid, MemberRole role) =>
      _project(projectId).update({'roles.$uid': role.name});

  /// Prenos vlasništva: novi vlasnik dobija ulogu owner, stari postaje admin.
  Future<void> transferOwnership(Project p, String newOwnerId) =>
      _project(p.id).update({'ownerId': newOwnerId, 'roles.$newOwnerId': 'owner', 'roles.${p.ownerId}': 'admin'});

  /// Upravitelj projekta dodaje kontakt direktno (bez koda).
  Future<void> addMember(String projectId, String uid, String name) => _project(projectId).update({
    'memberIds': FieldValue.arrayUnion([uid]),
    'roles.$uid': MemberRole.member.name,
    'memberNames.$uid': name,
  });

  Future<void> removeMember(String projectId, String uid) => _project(projectId).update({
    'memberIds': FieldValue.arrayRemove([uid]),
    'roles.$uid': FieldValue.delete(),
    'memberNames.$uid': FieldValue.delete(),
  });

  Future<void> leaveProject(Project p, String uid, String name) async {
    await logActivity(p.id, uid, name, 'member_left');
    await removeMember(p.id, uid);
  }

  /// Briše projekat sa svim sadržajem (samo vlasnik; Inbox se ne briše).
  Future<void> deleteProject(Project p) async {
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

    final tasks = await _sub(p.id, 'tasks').get();
    for (final t in tasks.docs) {
      await wipe(t.reference.collection('comments'));
    }
    // Projekti unutar grupe iz ranije verzije (sada sekcije) i njihov chat.
    final legacy = await _sub(p.id, 'projects').get();
    for (final l in legacy.docs) {
      await wipe(l.reference.collection('messages'));
    }
    for (final name in ['tasks', 'projects', 'habits', 'sprints', 'goals', 'messages', 'activity']) {
      await wipe(_sub(p.id, name));
    }
    final b = _db.batch();
    if (p.inviteCode != null) b.delete(_db.collection('inviteCodes').doc(p.inviteCode));
    b.delete(_project(p.id));
    await b.commit();
  }

  // ---------- Sekcije ----------

  Future<String> addSection(Project p, String name) async {
    final s = Section(id: Repository.newLocalId(), name: name);
    await _project(p.id).update({
      'sections': [...p.sections.map((x) => x.toMap()), s.toMap()],
    });
    return s.id;
  }

  Future<void> renameSection(Project p, String sectionId, String name) => _project(p.id).update({
    'sections': [for (final s in p.sections) (s.id == sectionId ? Section(id: s.id, name: name) : s).toMap()],
  });

  /// Pomjera sekciju za jedno mjesto gore ([delta] = -1) ili dolje (1).
  Future<void> moveSection(Project p, String sectionId, int delta) {
    final list = [...p.sections];
    final i = list.indexWhere((s) => s.id == sectionId);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= list.length) return Future.value();
    final s = list.removeAt(i);
    list.insert(j, s);
    return _project(p.id).update({'sections': list.map((x) => x.toMap()).toList()});
  }

  /// Briše sekciju; njeni zadaci ostaju u projektu, bez sekcije.
  Future<void> deleteSection(Project p, String sectionId, Iterable<TaskItem> tasks) {
    final b = _db.batch();
    b.update(_project(p.id), {
      'sections': [
        for (final s in p.sections)
          if (s.id != sectionId) s.toMap(),
      ],
    });
    for (final t in tasks.where((t) => t.sectionId == sectionId)) {
      b.update(_task(p.id, t.id), {
        'sectionId': null,
        'projectId': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return b.commit();
  }

  // ---------- Vlastita polja ----------

  Future<void> setFields(String projectId, List<CustomField> fields) =>
      _project(projectId).update({'fields': fields.map((f) => f.toMap()).toList()});

  // ---------- Prelazak s ranije verzije ----------

  /// Projekat iz ranije verzije: projekti unutar grupe postaju sekcije, a
  /// brojači zadataka se izračunaju jednom. Radi samo upravitelj projekta.
  Future<void> upgradeLegacyProject(Project p) async {
    final legacy = await _sub(p.id, 'projects').get();
    final tasks = await _sub(p.id, 'tasks').get();
    final done = tasks.docs.where((d) => d.data()['status'] == TaskStatus.done.name).length;
    await _project(p.id).update({
      'sections': [
        for (final d in legacy.docs)
          if (d.data()['archived'] != true) Section(id: d.id, name: (d.data()['name'] ?? '').toString()).toMap(),
      ],
      'taskCount': tasks.docs.length,
      'doneCount': done,
    });
  }

  /// Brojači zadataka projekta (ukupno i završeno).
  void _count(WriteBatch b, String projectId, {int total = 0, int done = 0}) {
    if (total == 0 && done == 0) return;
    b.update(_project(projectId), {
      if (total != 0) 'taskCount': FieldValue.increment(total),
      if (done != 0) 'doneCount': FieldValue.increment(done),
    });
  }

  void _countTx(Transaction tx, String projectId, {int total = 0, int done = 0}) {
    if (total == 0 && done == 0) return;
    tx.update(_project(projectId), {
      if (total != 0) 'taskCount': FieldValue.increment(total),
      if (done != 0) 'doneCount': FieldValue.increment(done),
    });
  }
}

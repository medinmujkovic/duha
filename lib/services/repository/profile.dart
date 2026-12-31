part of '../repository.dart';

/// Profil korisnika: plan dana, stilovi oznaka i šabloni projekata.
extension ProfileRepository on Repository {
  Stream<Map<String, dynamic>> streamProfile(String uid) => _user(uid).snapshots().map((d) => d.data() ?? const {});

  /// Plan dana: zadaci (u obliku "projekat/zadatak") izabrani za dan [dayKey].
  Future<void> setMyDay(String uid, String dayKey, List<String> taskKeys) => _user(uid).set({
    'myDay': {'date': dayKey, 'tasks': taskKeys},
  }, SetOptions(merge: true));

  /// Boja i emoji oznake (lično podešavanje svakog korisnika).
  Future<void> setTagStyle(String uid, String tag, {required int color, required String emoji}) => _user(uid).set({
    'tagStyles': {
      tag: {'color': color, 'emoji': emoji},
    },
  }, SetOptions(merge: true));

  Future<void> removeTagStyle(String uid, String tag) => _user(uid).update({
    FieldPath(['tagStyles', tag]): FieldValue.delete(),
  });

  Stream<List<Map<String, dynamic>>> streamTemplates(String uid) => _user(uid)
      .collection('templates')
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs) {...d.data(), 'id': d.id},
        ],
      );

  /// Šablon: {'name', 'sections': [naziv], 'tasks': [{'title', 'offsetDays', 'priority', 'section'}]}.
  Future<void> saveTemplate(
    String uid,
    String name,
    List<Map<String, dynamic>> tasks, {
    List<String> sections = const [],
    String emoji = '',
  }) => _user(uid).collection('templates').add({
    'name': name,
    'emoji': emoji,
    'sections': sections,
    'tasks': tasks,
    'createdAt': FieldValue.serverTimestamp(),
  });

  Future<void> deleteTemplate(String uid, String id) => _user(uid).collection('templates').doc(id).delete();

  // ---------- Nalog ----------

  /// Svi podaci korisnika kao JSON-ovi (za izvoz i preuzimanje).
  Future<Map<String, Object?>> exportMyData(String uid, List<Project> projects) async {
    Object? clean(Object? v) {
      if (v is Timestamp) return v.toDate().toIso8601String();
      if (v is Map) return {for (final e in v.entries) e.key.toString(): clean(e.value)};
      if (v is List) return [for (final x in v) clean(x)];
      return v;
    }

    final profile = await _user(uid).get();
    final templates = await _user(uid).collection('templates').get();
    final out = <String, Object?>{
      'app': 'Duha',
      'exportedAt': DateTime.now().toIso8601String(),
      'profile': clean(profile.data()),
      'templates': [
        for (final d in templates.docs) clean({'id': d.id, ...d.data()}),
      ],
      'projects': <Object?>[],
    };
    for (final p in projects) {
      final doc = await _project(p.id).get();
      final entry = <String, Object?>{'id': p.id, ...?(clean(doc.data()) as Map<String, Object?>?)};
      entry.remove('inviteCode');
      for (final name in ['tasks', 'habits', 'goals', 'sprints']) {
        final q = await _sub(p.id, name).get();
        entry[name] = [
          for (final d in q.docs) clean({'id': d.id, ...d.data()}),
        ];
      }
      (out['projects']! as List<Object?>).add(entry);
    }
    return out;
  }

  /// Projekti koje korisnik posjeduje s drugim članovima: prije brisanja
  /// naloga treba prenijeti vlasništvo ili ih obrisati.
  List<Project> ownedShared(String uid, List<Project> projects) => [
    for (final p in projects)
      if (p.ownerId == uid && p.memberIds.length > 1) p,
  ];

  /// Briše sve podatke korisnika: vlastite projekte i Inbox, članstva u
  /// tuđim projektima, šablone i profil.
  Future<void> deleteMyData(String uid, String name, List<Project> projects) async {
    if (ownedShared(uid, projects).isNotEmpty) throw StateError('owns-shared');
    for (final p in projects) {
      if (p.ownerId == uid) {
        await deleteProject(p);
      } else {
        await leaveProject(p, uid, name);
      }
    }
    final templates = await _user(uid).collection('templates').get();
    final b = _db.batch();
    for (final d in templates.docs) {
      b.delete(d.reference);
    }
    b.delete(_user(uid));
    await b.commit();
  }
}

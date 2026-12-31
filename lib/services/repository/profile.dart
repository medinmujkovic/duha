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
}

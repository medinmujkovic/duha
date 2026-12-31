import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../logic/habit_logic.dart';
import '../logic/rewards.dart';
import '../logic/task_logic.dart';
import '../models/activity.dart';
import '../models/habit.dart';
import '../models/message.dart';
import '../models/project.dart';
import '../models/sprint.dart';
import '../models/task.dart';

part 'repository/projects.dart';
part 'repository/tasks.dart';
part 'repository/chat.dart';
part 'repository/planning.dart';
part 'repository/profile.dart';

/// Sav pristup bazi (Cloud Firestore), podijeljen po oblastima u dijelove
/// ove biblioteke (`repository/*.dart`).
///
/// Struktura:
///   users/{uid}                                profil, plan dana, stilovi oznaka
///   users/{uid}/templates/{id}                 vlastiti šabloni projekata
///   inviteCodes/{code}                         -> { spaceId }
///   spaces/{projectId}                         projekat ili Inbox (sekcije, polja, članovi)
///   spaces/{projectId}/tasks/{id}              (+ /comments/{id})
///   spaces/{projectId}/messages/{id}           chat podijeljenog projekta
///   spaces/{projectId}/sprints/{id}
///   spaces/{projectId}/goals/{id}
///   spaces/{projectId}/habits/{id}             samo u Inboxu
///   spaces/{projectId}/activity/{id}
///
/// Naziv kolekcije `spaces` i ključ `spaceId` u pozivnicama ostali su iz ranije
/// verzije (vidi [Project]), da postojeći podaci rade bez prebacivanja.
///
/// Upisi ne čekaju server: Firestore ih odmah upiše u lokalnu kopiju i
/// sinhronizuje kad se veza vrati.
class Repository {
  Repository([FirebaseFirestore? db]) : _dbOverride = db;

  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _projects => _db.collection('spaces');
  DocumentReference<Map<String, dynamic>> _project(String id) => _projects.doc(id);
  CollectionReference<Map<String, dynamic>> _sub(String projectId, String name) => _project(projectId).collection(name);
  DocumentReference<Map<String, dynamic>> _task(String projectId, String id) => _sub(projectId, 'tasks').doc(id);
  DocumentReference<Map<String, dynamic>> _user(String uid) => _db.collection('users').doc(uid);

  static String inboxId(String uid) => 'p_$uid';

  static const _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static String newInviteCode() {
    final r = Random.secure();
    return List.generate(6, (_) => _codeChars[r.nextInt(_codeChars.length)]).join();
  }

  /// Kratak nasumičan ID (za sekcije i vlastita polja unutar dokumenta).
  static String newLocalId() {
    final r = Random.secure();
    return List.generate(10, (_) => _codeChars[r.nextInt(_codeChars.length)]).join().toLowerCase();
  }

  static Map<String, dynamic> _stamp(Map<String, dynamic> data, {bool created = false}) => {
    ...data,
    if (created) 'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  /// Upis koji ne čeka server (radi i bez interneta); greške se prijavljuju
  /// preko [onWriteError].
  void _commitLater(WriteBatch b) {
    b.commit().catchError((Object e) => onWriteError?.call(e));
  }

  /// Poziva se kad server odbije upis koji nije čekan.
  void Function(Object error)? onWriteError;

  // ======================= Aktivnost =======================

  Stream<List<Activity>> streamActivity(String projectId, {int limit = 50}) => _sub(
    projectId,
    'activity',
  ).orderBy('createdAt', descending: true).limit(limit).snapshots().map((q) => q.docs.map(Activity.fromDoc).toList());

  Future<void> logActivity(
    String projectId,
    String uid,
    String name,
    String action, {
    String? taskId,
    String? taskTitle,
  }) => _sub(projectId, 'activity').add(_activityData(uid, name, action, taskId, taskTitle, const []));

  Map<String, dynamic> _activityData(
    String uid,
    String name,
    String action,
    String? taskId,
    String? taskTitle,
    List<String> targets,
  ) => {
    'actorId': uid,
    'actorName': name,
    'action': action,
    'taskId': taskId,
    'taskTitle': taskTitle,
    'targetIds': targets,
    'createdAt': FieldValue.serverTimestamp(),
  };

  void _log(
    WriteBatch b,
    String projectId,
    String uid,
    String name,
    String action,
    String? taskId,
    String? taskTitle, {
    List<String> targets = const [],
  }) {
    // U Inboxu se aktivnost ne bilježi.
    if (projectId == inboxId(uid)) return;
    b.set(_sub(projectId, 'activity').doc(), _activityData(uid, name, action, taskId, taskTitle, targets));
  }
}

class JoinException implements Exception {
  JoinException(this.code);
  final String code;
  @override
  String toString() => 'JoinException($code)';
}

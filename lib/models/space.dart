import 'package:cloud_firestore/cloud_firestore.dart';

enum SpaceType { personal, group }

enum MemberRole { owner, admin, member }

/// Prostor je lični prostor korisnika ili grupa.
class Space {
  final String id;
  final String name;
  final SpaceType type;
  final String ownerId;
  final List<String> memberIds;
  final Map<String, MemberRole> roles;
  final Map<String, String> memberNames;
  final String? inviteCode;
  final int colorValue;
  final DateTime? createdAt;

  /// Server je potvrdio prostor. Novi prostor je prvo samo lokalno, pa se
  /// njegovi zadaci i projekti prate tek kad postoji i na serveru.
  final bool synced;

  const Space({
    required this.id,
    required this.name,
    required this.type,
    required this.ownerId,
    required this.memberIds,
    required this.roles,
    required this.memberNames,
    this.inviteCode,
    this.colorValue = 0xFF00897B,
    this.createdAt,
    this.synced = true,
  });

  bool get isPersonal => type == SpaceType.personal;

  MemberRole roleOf(String uid) => roles[uid] ?? MemberRole.member;

  bool canManage(String uid) {
    final r = roleOf(uid);
    return memberIds.contains(uid) && (r == MemberRole.owner || r == MemberRole.admin);
  }

  String nameOf(String uid) => memberNames[uid] ?? '?';

  factory Space.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawRoles = (d['roles'] as Map?)?.cast<String, dynamic>() ?? const {};
    final createdAt = d['createdAt'];
    return Space(
      id: doc.id,
      name: (d['name'] ?? '').toString(),
      type: d['type'] == 'personal' ? SpaceType.personal : SpaceType.group,
      ownerId: (d['ownerId'] ?? '').toString(),
      memberIds: List<String>.from(d['memberIds'] ?? const []),
      roles: rawRoles.map((k, v) => MapEntry(
            k,
            MemberRole.values.firstWhere((r) => r.name == v,
                orElse: () => MemberRole.member),
          )),
      memberNames: ((d['memberNames'] as Map?) ?? const {})
          .map((k, v) => MapEntry(k.toString(), v.toString())),
      inviteCode: d['inviteCode'] as String?,
      colorValue: (d['color'] as num?)?.toInt() ?? 0xFF00897B,
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
      synced: !doc.metadata.hasPendingWrites,
    );
  }
}

class Project {
  final String id;
  final String spaceId;
  final String name;
  final String description;
  final int colorValue;
  final bool archived;
  final String createdBy;
  final int taskCount;
  final int doneCount;

  const Project({
    required this.id,
    required this.spaceId,
    required this.name,
    this.description = '',
    this.colorValue = 0xFF5C6BC0,
    this.archived = false,
    this.createdBy = '',
    this.taskCount = 0,
    this.doneCount = 0,
  });

  /// Napredak od 0.0 do 1.0 (brojači se ažuriraju pri svakoj promjeni zadatka).
  double get progress {
    if (taskCount <= 0) return 0;
    return (doneCount / taskCount).clamp(0.0, 1.0).toDouble();
  }

  factory Project.fromDoc(String spaceId, DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Project(
      id: doc.id,
      spaceId: spaceId,
      name: (d['name'] ?? '').toString(),
      description: (d['description'] ?? '').toString(),
      colorValue: (d['color'] as num?)?.toInt() ?? 0xFF5C6BC0,
      archived: d['archived'] == true,
      createdBy: (d['createdBy'] ?? '').toString(),
      taskCount: (d['taskCount'] as num?)?.toInt() ?? 0,
      doneCount: (d['doneCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class Comment {
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime? createdAt;

  const Comment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    this.createdAt,
  });

  factory Comment.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final c = d['createdAt'];
    return Comment(
      id: doc.id,
      authorId: (d['authorId'] ?? '').toString(),
      authorName: (d['authorName'] ?? '').toString(),
      text: (d['text'] ?? '').toString(),
      createdAt: c is Timestamp ? c.toDate() : null,
    );
  }
}

/// Zapis u toku aktivnosti grupe.
class Activity {
  final String id;
  final String actorId;
  final String actorName;
  final String action;
  final String? taskId;
  final String? taskTitle;
  final List<String> targetIds;
  final DateTime? createdAt;

  const Activity({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.action,
    this.taskId,
    this.taskTitle,
    this.targetIds = const [],
    this.createdAt,
  });

  factory Activity.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final c = d['createdAt'];
    return Activity(
      id: doc.id,
      actorId: (d['actorId'] ?? '').toString(),
      actorName: (d['actorName'] ?? '').toString(),
      action: (d['action'] ?? '').toString(),
      taskId: d['taskId'] as String?,
      taskTitle: d['taskTitle'] as String?,
      targetIds: List<String>.from(d['targetIds'] ?? const []),
      createdAt: c is Timestamp ? c.toDate() : null,
    );
  }
}

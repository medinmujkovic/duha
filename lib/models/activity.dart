import 'package:cloud_firestore/cloud_firestore.dart';

class Comment {
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime? createdAt;
  final bool edited;

  const Comment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    this.createdAt,
    this.edited = false,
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
      edited: d['editedAt'] != null,
    );
  }
}

/// Zapis u toku aktivnosti podijeljenog projekta.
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

import 'package:cloud_firestore/cloud_firestore.dart';

/// Poruka u chatu grupe ili projekta.
class Message {
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final List<String> mentions;
  final DateTime? createdAt;

  const Message({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    this.mentions = const [],
    this.createdAt,
  });

  factory Message.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final c = d['createdAt'];
    return Message(
      id: doc.id,
      authorId: (d['authorId'] ?? '').toString(),
      authorName: (d['authorName'] ?? '').toString(),
      text: (d['text'] ?? '').toString(),
      mentions: List<String>.from(d['mentions'] ?? const []),
      createdAt: c is Timestamp ? c.toDate() : null,
    );
  }
}

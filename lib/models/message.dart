import 'package:cloud_firestore/cloud_firestore.dart';

/// Poruka u chatu grupe ili projekta.
class Message {
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final List<String> mentions;
  final DateTime? createdAt;

  /// Reakcije: emoji -> korisnici koji su reagovali.
  final Map<String, List<String>> reactions;

  /// Poruka na koju se odgovara (kratki izvod, da se prikaže bez dodatnog čitanja).
  final String? replyToId;
  final String? replyToAuthor;
  final String? replyToText;

  const Message({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    this.mentions = const [],
    this.createdAt,
    this.reactions = const {},
    this.replyToId,
    this.replyToAuthor,
    this.replyToText,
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
      reactions: {
        for (final e in ((d['reactions'] as Map?) ?? const {}).entries)
          if ((e.value as List?)?.isNotEmpty ?? false) e.key.toString(): List<String>.from(e.value as List),
      },
      replyToId: (d['replyTo'] as Map?)?['id'] as String?,
      replyToAuthor: (d['replyTo'] as Map?)?['author'] as String?,
      replyToText: (d['replyTo'] as Map?)?['text'] as String?,
    );
  }
}

part of '../repository.dart';

/// Chat podijeljenog projekta.
extension ChatRepository on Repository {
  CollectionReference<Map<String, dynamic>> _messages(String projectId) => _sub(projectId, 'messages');

  Stream<List<Message>> streamMessages(String projectId, {int limit = 200}) => _messages(
    projectId,
  ).orderBy('createdAt', descending: true).limit(limit).snapshots().map((q) => q.docs.map(Message.fromDoc).toList());

  /// Najduži citat poruke na koju se odgovara.
  static const _quoteLength = 140;

  Future<void> sendMessage(
    String projectId,
    String uid,
    String name,
    String text, {
    String? projectName,
    List<String> mentions = const [],
    Message? replyTo,
  }) {
    final b = _db.batch();
    b.set(_messages(projectId).doc(), {
      'authorId': uid,
      'authorName': name,
      'text': text,
      'mentions': mentions,
      'createdAt': FieldValue.serverTimestamp(),
      if (replyTo != null)
        'replyTo': {
          'id': replyTo.id,
          'author': replyTo.authorName,
          'text': replyTo.text.length > _quoteLength ? '${replyTo.text.substring(0, _quoteLength)}…' : replyTo.text,
        },
    });
    if (mentions.isNotEmpty) {
      _log(b, projectId, uid, name, 'mention_chat', null, projectName, targets: mentions);
    }
    return b.commit();
  }

  Future<void> deleteMessage(String projectId, String messageId) => _messages(projectId).doc(messageId).delete();

  /// Dodaje ili uklanja vlastitu reakciju na poruku.
  Future<void> toggleReaction(String projectId, Message m, String emoji, String uid) {
    final mine = m.reactions[emoji]?.contains(uid) ?? false;
    return _messages(projectId).doc(m.id).update({
      'reactions.$emoji': mine ? FieldValue.arrayRemove([uid]) : FieldValue.arrayUnion([uid]),
    });
  }

  /// Zadnjih [limit] poruka, za pretragu.
  Future<List<Message>> recentMessages(String projectId, {int limit = 300}) async {
    final q = await _messages(projectId).orderBy('createdAt', descending: true).limit(limit).get();
    return q.docs.map(Message.fromDoc).toList();
  }
}

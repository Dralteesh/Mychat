/// رسالة كما هي في السحابة (مشفّرة).
class RemoteMessage {
  const RemoteMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    required this.ciphertext,
    required this.nonce,
    required this.createdAt,
    this.replyToId,
    this.deliveredTo = const {},
    this.readBy = const {},
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String type;
  final String ciphertext;
  final String nonce;
  final DateTime createdAt;
  final String? replyToId;

  /// معرّفات من استلموا / قرأوا.
  final Set<String> deliveredTo;
  final Set<String> readBy;
}

class RemoteConversation {
  const RemoteConversation({required this.id, required this.kind, required this.memberIds});

  final String id;

  /// direct | group
  final String kind;
  final List<String> memberIds;
}

/// فشل دائم (صلاحيات/بيانات مرفوضة): لا فائدة من إعادة المحاولة.
class PermanentSendFailure implements Exception {
  const PermanentSendFailure([this.reason]);
  final String? reason;

  @override
  String toString() => 'PermanentSendFailure($reason)';
}

abstract class RemoteChatGateway {
  Stream<List<RemoteConversation>> watchConversations(String uid);

  /// دفعات من الرسائل الجديدة/المعدّلة (بما فيها تحديثات الاستلام والقراءة).
  Stream<List<RemoteMessage>> watchMessages(String conversationId);

  /// إرسال idempotent بمعرّف الرسالة. يرمي عند الفشل المؤقت، و[PermanentSendFailure] عند الدائم.
  Future<void> sendMessage(RemoteMessage message, {required List<String> memberIds});

  /// إشعار استلام/قراءة. قد لا يكتمل دون اتصال، فلا يُنتظر.
  Future<void> ack({
    required String conversationId,
    required List<String> messageIds,
    required String uid,
    required bool read,
  });
}

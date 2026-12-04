import '../entities/attachment.dart';
import '../entities/conversation.dart';
import '../entities/message.dart';
import '../entities/message_status.dart';
import '../entities/user.dart';

/// التخزين المحلي للمحادثات والرسائل (المصدر الأول للحقيقة في الواجهة).
abstract class ChatLocalStore {
  Stream<List<Conversation>> watchConversations();
  Stream<List<Message>> watchMessages(String conversationId);
  Stream<AppUser?> watchUser(String uid);

  Future<Conversation?> getConversation(String id);

  /// يُنشئ المحادثة إن لم توجد (ولا يغيّر الموجودة).
  Future<void> upsertConversation({
    required String id,
    required ConversationKind kind,
    required List<String> memberIds,
    String? title,
  });

  Future<AppUser?> getUser(String uid);
  Future<void> upsertUser(AppUser user);

  Future<Message?> getMessage(String id);

  /// يُدرج الرسالة ومرفقاتها إن لم تكن موجودة ويحدّث آخر رسالة وغير المقروء. يعيد true عند الإدراج.
  Future<bool> insertMessageIfAbsent(Message message, {required bool incoming});

  /// يحدّث حقول مرفق موجود (المسار المحلي بعد التنزيل، أو المسار البعيد والمفتاح بعد الرفع).
  Future<void> updateAttachment(String id, {String? localPath, String? remoteUrl, String? fileKey});

  /// الرسائل pending مرتبة من الأقدم.
  Future<List<Message>> pendingOutbox();

  /// ينقل الحالة إن سمحت [MessageStatus.canTransitionTo]. يعيد true عند التغيير.
  Future<bool> transition(String id, MessageStatus next, {DateTime? at, bool resetRetries = false});

  /// يزيد retryCount ويعيد القيمة الجديدة.
  Future<int> bumpRetry(String id);

  /// يجعل الرسائل الواردة غير المقروءة "مقروءة" ويصفّر العدّاد. يعيد معرّفاتها.
  Future<List<String>> markIncomingRead(String conversationId, String myUid, DateTime at);
}

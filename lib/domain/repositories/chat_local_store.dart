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

  /// سجلات المكالمات (رسائل `MessageType.call`) من كل المحادثات، الأحدث أولًا.
  Stream<List<Message>> watchCallLogs({int limit = 200});

  Future<Conversation?> getConversation(String id);

  /// يُنشئ المحادثة إن لم توجد (ولا يغيّر الموجودة).
  Future<void> upsertConversation({
    required String id,
    required ConversationKind kind,
    required List<String> memberIds,
    List<String> adminIds = const [],
    String? title,
  });

  /// يحدّث عنوان المجموعة وأعضاءها ومشرفيها. لا يفعل شيئًا إن لم توجد المحادثة.
  Future<void> updateGroupInfo(String id, {required String title, required List<String> memberIds, required List<String> adminIds});

  /// يحذف المحادثة (مع رسائلها ومرفقاتها) محليًا، ويسجّل وقت الحذف كي لا تعود رسائلها القديمة عند المزامنة.
  Future<void> deleteConversation(String id);

  /// «حذف لدي»: يحذف رسالة واحدة (ومرفقاتها) محليًا ويمنع عودتها عند المزامنة، ويحدّث آخر رسالة في المحادثة.
  Future<void> deleteMessage(String id);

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

  /// يضبط حالة كتم محادثة محلية (يتبع السحابة، انظر MuteService).
  Future<void> setMuted(String conversationId, bool muted);

  /// تثبيت/إلغاء تثبيت محادثة (محلي لهذا الجهاز فقط).
  Future<void> setPinned(String conversationId, bool pinned, {DateTime? at});

  /// أرشفة/إلغاء أرشفة محادثة (محلي لهذا الجهاز فقط).
  Future<void> setArchived(String conversationId, bool archived);
}

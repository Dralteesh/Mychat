/// مسارات Firestore في مكان واحد. المخطط الكامل في docs/firestore_schema.md.
class FirestorePaths {
  const FirestorePaths._();

  static const users = 'users';
  static String user(String uid) => 'users/$uid';
  static const conversations = 'conversations';
  static String conversation(String id) => 'conversations/$id';
  static String messages(String conversationId) => 'conversations/$conversationId/messages';
  static String message(String conversationId, String messageId) => 'conversations/$conversationId/messages/$messageId';
  static String userDevices(String uid) => 'users/$uid/devices';
  static String userMuted(String uid) => 'users/$uid/muted';
  static const calls = 'calls';
  static String call(String id) => 'calls/$id';
  static String callCandidates(String callId, String side) => 'calls/$callId/${side}Candidates';

  /// مسار Storage للملف المشفّر.
  static String attachment(String conversationId, String messageId, String attachmentId) =>
      'attachments/$conversationId/$messageId/$attachmentId';
}

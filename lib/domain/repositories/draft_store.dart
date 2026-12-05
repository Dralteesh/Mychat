/// مسودات الرسائل لكل محادثة (محلية ومشفّرة مع قاعدة البيانات، لا تغادر الجهاز).
abstract class DraftStore {
  /// نص المسودة أو null إن لم توجد.
  Future<String?> load(String conversationId);

  /// يحفظ المسودة. النص الفارغ (بعد التقليم) يحذفها.
  Future<void> save(String conversationId, String text);

  /// كل المسودات غير الفارغة {معرّف المحادثة: النص} وتتحدّث مع كل تغيير (لقائمة المحادثات).
  Stream<Map<String, String>> watchAll();
}

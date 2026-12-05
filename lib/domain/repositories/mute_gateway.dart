/// كتم المحادثات في السحابة (users/{uid}/muted/{conversationId}). وجود المستند = مكتومة.
/// السحابة هي مصدر الحقيقة كي ينتقل الكتم بين أجهزة المستخدم ويعرفه المرسِل السحابي.
abstract class MuteGateway {
  /// معرّفات المحادثات المكتومة حاليًا (يبثّ عند كل تغيّر، ويشمل الكتابات المحلية المعلّقة).
  Stream<Set<String>> watchMuted(String uid);

  /// كتم/إلغاء كتم. دون اتصال يُحفظ محليًا في SDK ويُرفع لاحقًا (قد لا يكتمل الـFuture فورًا).
  Future<void> setMuted(String uid, String conversationId, bool muted);
}

/// معرّفات المحادثات. الفردية: uidA_uidB مرتبين أبجديًا (انظر docs/firestore_schema.md).
class ConversationIds {
  const ConversationIds._();

  static String direct(String a, String b) {
    if (a == b) throw ArgumentError('لا محادثة فردية مع النفس');
    final s = [a, b]..sort();
    return '${s[0]}_${s[1]}';
  }

  /// أول عضو غير [me]، أو null.
  static String? otherMember(List<String> members, String me) {
    for (final m in members) {
      if (m != me) return m;
    }
    return null;
  }
}

/// حالة الرسالة. الترتيب مهم: لا نرجع إلى حالة أدنى (باستثناء failed -> pending عند إعادة المحاولة).
enum MessageStatus {
  pending,
  sent,
  delivered,
  read,
  failed;

  /// هل يمكن الانتقال من هذه الحالة إلى [next]؟
  bool canTransitionTo(MessageStatus next) {
    if (this == failed) return next == pending;
    if (next == failed) return this == pending;
    return next.index > index;
  }

  static MessageStatus fromName(String name) =>
      MessageStatus.values.firstWhere((s) => s.name == name, orElse: () => MessageStatus.pending);
}

/// عبر أي قناة وصلت/خرجت الرسالة.
enum Transport {
  internet,
  nearby,
  mesh;

  static Transport fromName(String name) =>
      Transport.values.firstWhere((t) => t.name == name, orElse: () => Transport.internet);
}

enum MessageType {
  text,
  image,
  video,
  audio,
  file,
  location,

  /// سجل مكالمة (رسالة نظام محلية فقط، لا تُرسل ولا تُشفَّر). انظر domain/call_log.dart.
  call;

  static MessageType fromName(String name) =>
      MessageType.values.firstWhere((t) => t.name == name, orElse: () => MessageType.text);
}

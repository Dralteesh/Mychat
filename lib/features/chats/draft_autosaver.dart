import 'dart:async';

import '../../domain/repositories/draft_store.dart';

/// يحفظ مسودة محادثة بتأخير (debounce) كي لا نكتب في القاعدة مع كل حرف.
/// الأخطاء لا تُسقط الواجهة: فقدان مسودة أهون من تعطّل الكتابة.
class DraftAutosaver {
  DraftAutosaver({
    required this.store,
    required this.conversationId,
    this.delay = const Duration(milliseconds: 600),
  });

  final DraftStore store;
  final String conversationId;
  final Duration delay;

  Timer? _timer;
  String? _pending;

  /// المسودة المحفوظة (لملء الحقل عند الفتح).
  Future<String?> restore() async {
    try {
      return await store.load(conversationId);
    } catch (_) {
      return null;
    }
  }

  /// عند كل تغيّر في الحقل.
  void onChanged(String text) {
    _pending = text;
    _timer?.cancel();
    _timer = Timer(delay, flush);
  }

  /// يكتب فورًا ما هو معلّق (عند مغادرة الشاشة).
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    final text = _pending;
    if (text == null) return;
    _pending = null;
    await _write(text);
  }

  /// بعد الإرسال: يحذف المسودة ويُلغي أي حفظ معلّق.
  Future<void> clear() async {
    _timer?.cancel();
    _timer = null;
    _pending = null;
    await _write('');
  }

  Future<void> _write(String text) async {
    try {
      await store.save(conversationId, text);
    } catch (_) {}
  }
}

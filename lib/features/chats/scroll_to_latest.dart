import 'package:flutter/material.dart';

/// مرجع خفيف لرسالة (يفصل المنطق عن كيان Message فيسهل اختباره).
class MsgRef {
  const MsgRef(this.id, this.senderId);
  final String id;
  final String senderId;
}

/// يعدّ الرسائل الواردة الجديدة أثناء ابتعاد المستخدم عن آخر الدردشة.
/// منطق خالص: لا يعرف ScrollController.
class NewMessageCounter {
  String? _lastId;
  int pending = 0;

  /// يُستدعى عند كل تغيّر للقائمة (الأقدم أولًا) و[away] = المستخدم بعيد عن الأحدث.
  /// يعيد true إن كانت الرسالة الجديدة الأحدث من المستخدم نفسه (فيُنزَل للأسفل تلقائيًا).
  bool onMessages(List<MsgRef> messages, {required String me, required bool away}) {
    if (messages.isEmpty) {
      _lastId = null;
      pending = 0;
      return false;
    }
    final newest = messages.last;
    final prev = _lastId;
    _lastId = newest.id;
    if (prev == null || prev == newest.id) {
      if (!away) pending = 0;
      return false;
    }
    final i = messages.indexWhere((m) => m.id == prev);
    // إن لم نجد المرجع (حُذف/استُبدل) لا نخمّن العدد.
    final fresh = i < 0 ? const <MsgRef>[] : messages.sublist(i + 1);
    final incoming = fresh.where((m) => m.senderId != me).length;
    if (!away) {
      pending = 0;
    } else {
      pending += incoming;
    }
    return newest.senderId == me;
  }

  /// عند عودة المستخدم لآخر الدردشة.
  void reset() => pending = 0;
}

/// هل ابتعد المستخدم؟ القائمة معكوسة فالإزاحة 0 = الأحدث.
bool isAwayFromLatest(double offset, {double threshold = 240}) => offset > threshold;

String scrollToLatestLabel(String languageCode) => languageCode == 'ar' ? 'الانتقال إلى الأحدث' : 'Scroll to latest';

/// زر عائم صغير مع شارة بعدد الرسائل الجديدة.
class ScrollToLatestButton extends StatelessWidget {
  const ScrollToLatestButton({super.key, required this.visible, required this.count, required this.onPressed});

  final bool visible;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedScale(
        scale: visible ? 1 : 0,
        duration: const Duration(milliseconds: 150),
        child: Badge(
          isLabelVisible: count > 0,
          label: Text(count > 99 ? '99+' : '$count'),
          child: FloatingActionButton.small(
            heroTag: null,
            tooltip: scrollToLatestLabel(lang),
            onPressed: onPressed,
            child: const Icon(Icons.keyboard_arrow_down),
          ),
        ),
      ),
    );
  }
}

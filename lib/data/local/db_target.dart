import 'package:equatable/equatable.dart';

enum DbTargetKind {
  /// وضع محلي بلا Firebase: الملف القديم `mychat.sqlite`.
  local,

  /// حساب مسجّل: ملف خاص به `mychat_<uid>.sqlite`.
  account,

  /// لا حساب بعد (قبل الدخول/أثناء استعادة الجلسة): قاعدة مؤقتة في الذاكرة لا تُكتب على القرص.
  none,
}

/// أي قاعدة بيانات تُفتح الآن. لكل حساب ملف منفصل كي لا يرى حسابٌ بيانات حساب آخر على الجهاز نفسه.
class DbTarget extends Equatable {
  const DbTarget.local()
      : kind = DbTargetKind.local,
        uid = null;
  const DbTarget.account(String this.uid) : kind = DbTargetKind.account;
  const DbTarget.none()
      : kind = DbTargetKind.none,
        uid = null;

  /// اسم ملف القاعدة القديم (قبل فصل الحسابات).
  static const legacyFileName = 'mychat.sqlite';

  final DbTargetKind kind;
  final String? uid;

  /// null = في الذاكرة.
  String? get fileName {
    switch (kind) {
      case DbTargetKind.local:
        return legacyFileName;
      case DbTargetKind.account:
        return 'mychat_${safeUidSegment(uid!)}.sqlite';
      case DbTargetKind.none:
        return null;
    }
  }

  @override
  List<Object?> get props => [kind, uid];
}

/// جزء اسم ملف آمن من uid. الحروف والأرقام و`-` تبقى، وغيرها (بما فيه `_`) يُرمَّز `_x<hex>_`
/// فيكون التحويل فريدًا (لا يتصادم uidان مختلفان على ملف واحد).
String safeUidSegment(String uid) {
  final b = StringBuffer();
  for (final r in uid.runes) {
    final ok = (r >= 0x30 && r <= 0x39) || (r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A) || r == 0x2D;
    if (ok) {
      b.writeCharCode(r);
    } else {
      b.write('_x${r.toRadixString(16)}_');
    }
  }
  return b.toString();
}

/// يقرّر قاعدة البيانات المناسبة (منطق خالص).
/// - بلا Firebase: القاعدة المحلية القديمة.
/// - أثناء استعادة الجلسة: آخر حساب معروف ([lastUid]) كي لا تظهر قائمة فارغة لحظة البدء، وإلا لا شيء.
/// - مسجّل: ملف الحساب. غير مسجّل: لا شيء (لا قاعدة دائمة بلا حساب).
DbTarget resolveDbTarget({
  required bool firebaseReady,
  required bool authLoading,
  required String? uid,
  required String? lastUid,
}) {
  if (!firebaseReady) return const DbTarget.local();
  if (authLoading) {
    return (lastUid == null || lastUid.isEmpty) ? const DbTarget.none() : DbTarget.account(lastUid);
  }
  if (uid == null || uid.isEmpty) return const DbTarget.none();
  return DbTarget.account(uid);
}

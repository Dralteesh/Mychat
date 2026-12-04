/// تحقق وتطبيع مدخلات الهوية. منطق خالص بلا اعتماد على Flutter.
class InputValidators {
  const InputValidators._();

  static const nameMin = 2;
  static const nameMax = 40;
  static const aboutMax = 140;
  static const otpLength = 6;

  /// يحوّل الأرقام العربية-الهندية (٠-٩) والفارسية (۰-۹) إلى لاتينية.
  static String normalizeDigits(String input) {
    final b = StringBuffer();
    for (final r in input.runes) {
      if (r >= 0x0660 && r <= 0x0669) {
        b.writeCharCode(0x30 + (r - 0x0660));
      } else if (r >= 0x06F0 && r <= 0x06F9) {
        b.writeCharCode(0x30 + (r - 0x06F0));
      } else {
        b.writeCharCode(r);
      }
    }
    return b.toString();
  }

  /// يعيد رقمًا بصيغة E.164 (+ ثم 8 إلى 15 رقمًا، لا يبدأ بصفر) أو null.
  /// لا نخمّن رمز الدولة: على المستخدم كتابته (+ أو 00).
  static String? normalizePhone(String input) {
    var s = normalizeDigits(input.trim()).replaceAll(RegExp(r'[\s\-().]'), '');
    if (s.startsWith('00')) s = '+${s.substring(2)}';
    return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(s) ? s : null;
  }

  /// يعيد رمز التحقق (6 أرقام) أو null.
  static String? normalizeOtp(String input) {
    final s = normalizeDigits(input).replaceAll(RegExp(r'[\s\-]'), '');
    return RegExp('^\\d{$otpLength}\$').hasMatch(s) ? s : null;
  }

  /// يطوي المسافات ويتحقق من الطول (2 إلى 40). يعيد null إن كان غير صالح.
  static String? normalizeDisplayName(String input) {
    final s = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    final n = s.runes.length;
    return (n >= nameMin && n <= nameMax) ? s : null;
  }

  /// النبذة اختيارية: تُقصّ المسافات وتُقتطع عند 140 حرفًا.
  static String normalizeAbout(String input) {
    final s = input.trim();
    if (s.runes.length <= aboutMax) return s;
    return String.fromCharCodes(s.runes.take(aboutMax));
  }
}

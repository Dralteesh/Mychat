import 'package:flutter/widgets.dart';

/// نصوص المكوّنات المشتركة. تُنقل إلى ملفات arb عند دمج واجهة الدفعات القادمة (لتجنّب تعارض الدمج).
class UiStrings {
  const UiStrings._(this._ar);

  factory UiStrings.forLanguage(String code) => UiStrings._(code == 'ar');

  static UiStrings of(BuildContext context) => UiStrings.forLanguage(Localizations.localeOf(context).languageCode);

  final bool _ar;

  String get retry => _ar ? 'إعادة المحاولة' : 'Retry';
  String get cancel => _ar ? 'إلغاء' : 'Cancel';
  String get confirm => _ar ? 'تأكيد' : 'Confirm';
  String get loading => _ar ? 'جارٍ التحميل' : 'Loading';
  String get showPassword => _ar ? 'إظهار كلمة المرور' : 'Show password';
  String get hidePassword => _ar ? 'إخفاء كلمة المرور' : 'Hide password';
  String get play => _ar ? 'تشغيل' : 'Play';
  String get pause => _ar ? 'إيقاف مؤقت' : 'Pause';
  String get download => _ar ? 'تنزيل' : 'Download';
  String get somethingWrong => _ar ? 'حدث خطأ ما' : 'Something went wrong';
}

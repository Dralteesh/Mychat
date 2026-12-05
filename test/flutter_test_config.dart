import 'dart:async';

import 'package:intl/date_symbol_data_local.dart';

/// يُنفَّذ قبل كل ملف اختبار في test/. بيانات تواريخ intl لا تُحمَّل تلقائيًا خارج MaterialApp،
/// فأي DateFormat بلغة صريحة ('en' أو 'ar') يرمي LocaleDataException في اختبارات الوحدة.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await initializeDateFormatting();
  await testMain();
}

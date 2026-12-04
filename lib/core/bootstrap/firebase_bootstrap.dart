import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// يهيّئ Firebase دون إسقاط التطبيق إن لم تكن ملفات الإعداد موجودة
/// (google-services.json / GoogleService-Info.plist). يعيد true عند النجاح.
/// عند الفشل يعمل التطبيق محليًا فقط (offline) إلى أن يُضبط Firebase.
Future<bool> initFirebase() async {
  try {
    await Firebase.initializeApp();
    return true;
  } catch (e) {
    debugPrint('Firebase غير مهيّأ، وضع محلي فقط: $e');
    return false;
  }
}

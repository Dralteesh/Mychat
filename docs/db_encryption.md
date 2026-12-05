# تشفير القاعدة المحلية (SQLCipher): المرحلة 8

وحدة مستقلة تُنفَّذ على 3 خطوات. لا تغيّر الخطوة 1 أي ملف قائم.

## الخطوة 1 ✅ المفتاح وقرار الفتح
- `services/privacy/db_key_service.dart`: مفتاح 256 بت (hex) في `flutter_secure_storage`. عند تعذّر قراءة المفتاح يُرمى `DbKeyUnavailable` ولا يُولَّد بديل (حتى لا تضيع قاعدة مشفّرة قائمة).
- `data/local/db_file_format.dart`: `decideDbOpenPlan` يقرّر: إنشاء مشفّر / فتح مشفّر / ترحيل ملف عادي / مفتاح مفقود.

## الخطوة 2 (التالية): الاتصال والترحيل
- استبدال `sqlite3_flutter_libs` بـ`sqlcipher_flutter_libs`.
- `openEncryptedAppDatabase` مع `PRAGMA key`، وترحيل الملف العادي بـ`sqlcipher_export` ثم حذف الأصل.
- حالة `keyLost`: رسالة واضحة وخيار البدء من جديد.

## الخطوة 3: الدمج
- `databaseProvider` يستخدم الاتصال المشفّر، و`LocalDataWiper` يحذف المفتاح مع المسح.

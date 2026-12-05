# تشفير القاعدة المحلية (SQLCipher): المرحلة 8

## ما أُنجز
- `services/privacy/db_key_service.dart`: مفتاح 256 بت (hex) في `flutter_secure_storage`. تعذّر قراءته يرمي `DbKeyUnavailable` ولا يُولَّد بديل.
- `data/local/db_file_format.dart`: `decideDbOpenPlan` (إنشاء/فتح/ترحيل/مفتاح مفقود) و`planMigrationRecovery` (استرداد ترحيل انقطع).
- `data/local/encrypted_connection.dart`: `openEncryptedAppDatabase`، ويستخدمه `databaseProvider`.
- `pubspec.yaml`: `sqlcipher_flutter_libs` و`sqlite3` بدل `sqlite3_flutter_libs` (لا يجتمعان على أندرويد).

## السلوك
- مفتاح خام `PRAGMA key = "x'<hex>'"` (دون KDF بطيء).
- يرفض فتح القاعدة إن لم تكن SQLCipher مرتبطة فعلًا (`cipher_version` فارغ)، كي لا تُكتب بيانات عادية بصمت.
- ترحيل الملف القديم (مرة واحدة): تصدير إلى `.enc` بـ`sqlcipher_export` ← تحقق (عدد الكائنات و`user_version`) ← الأصل إلى `.bak` ← تبديل ← حذف `.bak`. أي انقطاع يُسترد عند التشغيل التالي.
- مفتاح مفقود لملف مشفّر: تُنشأ قاعدة جديدة (القديمة غير قابلة للقراءة أصلًا). سببها غالبًا مسح التخزين الآمن أو استعادة نسخة احتياطية.
- مسح بيانات الجهاز (`clearAllTables`) يبقي المفتاح، فلا حاجة لتغيير `LocalDataWiper`.

## ما لا تغطيه اختبارات CI
المنطق الخالص مختبَر. التصدير والفتح الفعليان يحتاجان SQLCipher على جهاز حقيقي: اختبر يدويًا (1) تثبيت جديد، (2) ترقية فوق نسخة قديمة فيها رسائل.

import 'database.dart';

/// يحذف كل صفوف كل الجداول في معاملة واحدة (ملف القاعدة يبقى فارغًا وجاهزًا).
/// تأجيل فحص المفاتيح الأجنبية حتى الإنهاء كي لا يهم ترتيب الحذف.
Future<void> clearAllTables(AppDatabase db) {
  return db.transaction(() async {
    await db.customStatement('PRAGMA defer_foreign_keys = ON');
    for (final table in db.allTables) {
      await db.delete(table).go();
    }
  });
}

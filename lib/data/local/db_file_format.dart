/// قرار فتح القاعدة عند بدء التشغيل (منطق خالص قابل للاختبار).
enum DbOpenPlan {
  /// لا ملف (أو فارغ): تُنشأ قاعدة جديدة مشفّرة.
  createEncrypted,

  /// ملف مشفّر ومفتاحه موجود: يُفتح مباشرة.
  openEncrypted,

  /// ملف SQLite عادي (من نسخة قديمة): يُرحَّل إلى قاعدة مشفّرة.
  migratePlaintext,

  /// ملف مشفّر لكن المفتاح مفقود: لا يمكن فتحه أبدًا.
  keyLost,
}

/// بداية أي ملف SQLite غير مشفّر: "SQLite format 3\0".
const _plainHeader = [0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66, 0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00];

bool isPlainSqliteHeader(List<int> header) {
  if (header.length < _plainHeader.length) return false;
  for (var i = 0; i < _plainHeader.length; i++) {
    if (header[i] != _plainHeader[i]) return false;
  }
  return true;
}

DbOpenPlan decideDbOpenPlan({
  required bool fileExists,
  required int fileLength,
  required List<int> header,
  required bool hasKey,
}) {
  if (!fileExists || fileLength == 0) return DbOpenPlan.createEncrypted;
  if (isPlainSqliteHeader(header)) return DbOpenPlan.migratePlaintext;
  return hasKey ? DbOpenPlan.openEncrypted : DbOpenPlan.keyLost;
}

/// خطوات استرداد ترحيل انقطع (انقطاع التيار أو إغلاق التطبيق وسطه). منطق خالص.
enum DbRecoveryAction { deleteTemp, restoreBackup, deleteBackup }

/// الترحيل: يُكتب `.enc` ثم يُتحقَّق منه، ثم الأصل ← `.bak`، ثم `.enc` ← الأصل، ثم يُحذف `.bak`.
/// الترتيب في القائمة هو ترتيب التنفيذ.
List<DbRecoveryAction> planMigrationRecovery({
  required bool finalExists,
  required bool tempExists,
  required bool backupExists,
}) {
  final out = <DbRecoveryAction>[];
  if (tempExists) out.add(DbRecoveryAction.deleteTemp); // ناقص دائمًا: الاكتمال يعني إعادة تسميته
  if (!finalExists && backupExists) {
    out.add(DbRecoveryAction.restoreBackup); // انقطع بين النقلتين: نعيد الأصل ثم يُعاد الترحيل
  } else if (finalExists && backupExists) {
    out.add(DbRecoveryAction.deleteBackup); // اكتمل الترحيل ولم يُحذف النسخ الاحتياطي
  }
  return out;
}

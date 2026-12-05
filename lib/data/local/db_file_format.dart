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

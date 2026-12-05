import 'dart:io';

import 'package:path/path.dart' as p;

/// ملفات مرافقة لقاعدة SQLite (سجل WAL، ومؤقتات ترحيل التشفير).
const dbSidecarSuffixes = ['-wal', '-shm', '-journal', '.enc', '.bak'];

/// ينقل القاعدة القديمة غير المرتبطة بحساب إلى ملف [targetName] (تبنّيها لأول حساب يدخل بعد الترقية).
/// لا يفعل شيئًا إن كان للحساب ملفه أصلًا (أو نسخة ترحيل جارية له) أو لم يوجد ملف قديم.
/// الملفات المرافقة تُنقل أولًا والرئيسي أخيرًا: أي انقطاع وسط العملية يُستأنف عند التشغيل التالي.
/// يعيد true إن جرى التبنّي.
bool adoptLegacyDatabase(String dirPath, {required String legacyName, required String targetName}) {
  if (legacyName == targetName) return false;
  final legacy = File(p.join(dirPath, legacyName));
  final target = File(p.join(dirPath, targetName));

  if (target.existsSync() || File('${target.path}.bak').existsSync()) return false;
  if (!legacy.existsSync() && !File('${legacy.path}.bak').existsSync()) return false;

  for (final s in dbSidecarSuffixes) {
    final f = File('${legacy.path}$s');
    if (f.existsSync()) f.renameSync('${target.path}$s');
  }
  if (legacy.existsSync()) legacy.renameSync(target.path);
  return true;
}

/// يحذف ملف قاعدة وكل مرافقاته (مسح بيانات حساب عند تسجيل الخروج).
void deleteDatabaseFiles(String dirPath, String fileName) {
  for (final s in ['', ...dbSidecarSuffixes]) {
    final f = File(p.join(dirPath, '$fileName$s'));
    if (f.existsSync()) f.deleteSync();
  }
}

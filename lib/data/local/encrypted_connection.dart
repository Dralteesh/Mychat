import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../services/privacy/db_key_service.dart';
import 'db_files.dart';
import 'db_file_format.dart';

/// ربط SQLCipher بدل مكتبة SQLite العادية على أندرويد. يُستدعى في كل خيط (isolate) يفتح القاعدة.
void useSqlCipher() {
  open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
}

/// فتح القاعدة مشفّرة (SQLCipher، مفتاح 256 بت من التخزين الآمن) في خيط منفصل.
/// - لا ملف: تُنشأ قاعدة مشفّرة.
/// - ملف عادي (نسخة قديمة): يُرحَّل مرة واحدة بأمان (نسخة احتياطية حتى يكتمل).
/// - مفتاح مفقود لملف مشفّر: لا يمكن فتحه أبدًا، فتُنشأ قاعدة جديدة (البيانات المحلية غير قابلة للقراءة أصلًا).
///
/// [fileName]: ملف الحساب. [adoptLegacyFrom]: اسم ملف قديم يُنقل إليه عند أول فتح إن لم يوجد ملف الحساب
/// (التبنّي يسبق التحقق من التشفير والترحيل فيعمل عليه المنطق نفسه).
LazyDatabase openEncryptedAppDatabase(
  DbKeyService keys, {
  String fileName = 'mychat.sqlite',
  String? adoptLegacyFrom,
}) =>
    LazyDatabase(() async {
      await applyWorkaroundToOpenSqlCipherOnOldAndroidVersions();
      final dir = await getApplicationDocumentsDirectory();
      if (adoptLegacyFrom != null) {
        adoptLegacyDatabase(dir.path, legacyName: adoptLegacyFrom, targetName: fileName);
      }
      final file = File(p.join(dir.path, fileName));

      await _recoverInterrupted(file);

      final plan = decideDbOpenPlan(
        fileExists: file.existsSync(),
        fileLength: file.existsSync() ? file.lengthSync() : 0,
        header: await _readHeader(file),
        hasKey: await keys.hasKey(),
      );

      if (plan == DbOpenPlan.keyLost) {
        _deleteDbFiles(file);
      }
      final key = await keys.ensureKey();
      if (plan == DbOpenPlan.migratePlaintext) {
        await _migratePlaintext(file, key);
      }

      return NativeDatabase.createInBackground(
        file,
        isolateSetup: () async => useSqlCipher(),
        setup: (db) => _unlock(db, key),
      );
    });

/// يضبط المفتاح ويتحقق أن SQLCipher مرتبطة فعلًا (وإلا يُتجاهل PRAGMA key ويُكتب نص عادي بصمت).
void _unlock(Database db, String hexKey) {
  db.execute('PRAGMA key = "x\'$hexKey\'";');
  final v = db.select('PRAGMA cipher_version;');
  final version = v.isEmpty ? null : v.first.values.first;
  if (version is! String || version.isEmpty) {
    throw StateError('SQLCipher غير مرتبطة: رفضنا فتح القاعدة بلا تشفير');
  }
  db.select('SELECT count(*) FROM sqlite_master;'); // يرمي إن كان المفتاح خاطئًا
}

Future<List<int>> _readHeader(File f) async {
  if (!f.existsSync()) return const [];
  final raf = await f.open();
  try {
    return await raf.read(16);
  } finally {
    await raf.close();
  }
}

String _tmp(File f) => '${f.path}.enc';
String _bak(File f) => '${f.path}.bak';

void _deleteIfExists(String path) {
  final f = File(path);
  if (f.existsSync()) f.deleteSync();
}

void _deleteDbFiles(File f) {
  for (final suffix in const ['', '-wal', '-shm', '-journal']) {
    _deleteIfExists('${f.path}$suffix');
  }
}

Future<void> _recoverInterrupted(File f) async {
  final actions = planMigrationRecovery(
    finalExists: f.existsSync(),
    tempExists: File(_tmp(f)).existsSync(),
    backupExists: File(_bak(f)).existsSync(),
  );
  for (final a in actions) {
    switch (a) {
      case DbRecoveryAction.deleteTemp:
        _deleteIfExists(_tmp(f));
      case DbRecoveryAction.restoreBackup:
        File(_bak(f)).renameSync(f.path);
      case DbRecoveryAction.deleteBackup:
        _deleteIfExists(_bak(f));
    }
  }
}

/// ترحيل ملف عادي إلى مشفّر: تصدير إلى `.enc` والتحقق منه، ثم أصل ← `.bak` ← تبديل ← حذف `.bak`.
Future<void> _migratePlaintext(File f, String hexKey) async {
  final plainPath = f.path;
  final tmpPath = _tmp(f);
  _deleteIfExists(tmpPath);

  await Isolate.run(() {
    useSqlCipher();
    final plain = sqlite3.open(plainPath);
    try {
      final cv = plain.select('PRAGMA cipher_version;');
      if (cv.isEmpty || (cv.first.values.first as String?)?.isNotEmpty != true) {
        throw StateError('SQLCipher غير مرتبطة: لا ترحيل');
      }
      final escaped = tmpPath.replaceAll("'", "''");
      plain.execute('ATTACH DATABASE \'$escaped\' AS encrypted KEY "x\'$hexKey\'";');
      plain.execute("SELECT sqlcipher_export('encrypted');");
      final version = plain.select('PRAGMA user_version;').first.values.first as int;
      plain.execute('PRAGMA encrypted.user_version = $version;');
      final expected = plain.select('SELECT count(*) FROM sqlite_master;').first.values.first as int;
      plain.execute('DETACH DATABASE encrypted;');

      // تحقق: يُفتح بالمفتاح ويحمل العدد نفسه من الكائنات.
      final enc = sqlite3.open(tmpPath);
      try {
        enc.execute('PRAGMA key = "x\'$hexKey\'";');
        final actual = enc.select('SELECT count(*) FROM sqlite_master;').first.values.first as int;
        final v2 = enc.select('PRAGMA user_version;').first.values.first as int;
        if (actual != expected || v2 != version) throw StateError('فشل التحقق من القاعدة المشفّرة');
      } finally {
        enc.dispose();
      }
    } finally {
      plain.dispose();
    }
  });

  // التبديل: بعد أي انقطاع يتولى _recoverInterrupted الأمر عند التشغيل التالي.
  f.renameSync(_bak(f));
  File(tmpPath).renameSync(plainPath);
  _deleteIfExists(_bak(f));
  for (final suffix in const ['-wal', '-shm', '-journal']) {
    _deleteIfExists('$plainPath$suffix'); // بقايا الملف العادي القديم
  }
}

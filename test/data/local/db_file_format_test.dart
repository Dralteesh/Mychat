import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/db_file_format.dart';

void main() {
  recoveryTests();
  final plain = [...ascii.encode('SQLite format 3'), 0, 1, 2, 3];
  final cipher = List<int>.generate(16, (i) => (i * 37 + 11) % 256);

  test('التعرّف على رأس SQLite العادي', () {
    expect(isPlainSqliteHeader(plain), isTrue);
    expect(isPlainSqliteHeader(cipher), isFalse);
    expect(isPlainSqliteHeader([1, 2, 3]), isFalse);
    expect(isPlainSqliteHeader(const []), isFalse);
  });

  test('لا ملف أو ملف فارغ: إنشاء مشفّر', () {
    expect(decideDbOpenPlan(fileExists: false, fileLength: 0, header: const [], hasKey: false), DbOpenPlan.createEncrypted);
    expect(decideDbOpenPlan(fileExists: true, fileLength: 0, header: const [], hasKey: true), DbOpenPlan.createEncrypted);
  });

  test('ملف عادي: ترحيل (سواء وُجد مفتاح أم لا)', () {
    for (final k in [true, false]) {
      expect(decideDbOpenPlan(fileExists: true, fileLength: 4096, header: plain, hasKey: k), DbOpenPlan.migratePlaintext);
    }
  });

  test('ملف مشفّر: فتح بالمفتاح، أو keyLost بدونه', () {
    expect(decideDbOpenPlan(fileExists: true, fileLength: 4096, header: cipher, hasKey: true), DbOpenPlan.openEncrypted);
    expect(decideDbOpenPlan(fileExists: true, fileLength: 4096, header: cipher, hasKey: false), DbOpenPlan.keyLost);
  });
}

void recoveryTests() {
  group('planMigrationRecovery', () {
    test('لا شيء معلّق', () {
      expect(planMigrationRecovery(finalExists: true, tempExists: false, backupExists: false), isEmpty);
      expect(planMigrationRecovery(finalExists: false, tempExists: false, backupExists: false), isEmpty);
    });
    test('مؤقت ناقص يُحذف', () {
      expect(planMigrationRecovery(finalExists: true, tempExists: true, backupExists: false), [DbRecoveryAction.deleteTemp]);
    });
    test('انقطع بين النقلتين: يُستعاد الأصل', () {
      expect(planMigrationRecovery(finalExists: false, tempExists: true, backupExists: true),
          [DbRecoveryAction.deleteTemp, DbRecoveryAction.restoreBackup]);
      expect(planMigrationRecovery(finalExists: false, tempExists: false, backupExists: true), [DbRecoveryAction.restoreBackup]);
    });
    test('اكتمل الترحيل: يُحذف النسخ الاحتياطي', () {
      expect(planMigrationRecovery(finalExists: true, tempExists: false, backupExists: true), [DbRecoveryAction.deleteBackup]);
    });
  });
}

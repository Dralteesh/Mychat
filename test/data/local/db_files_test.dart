import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/db_files.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('mychat_dbfiles_'));
  tearDown(() => dir.deleteSync(recursive: true));

  File f(String name) => File(p.join(dir.path, name));
  void write(String name, String content) => f(name).writeAsStringSync(content);
  String read(String name) => f(name).readAsStringSync();

  const legacy = 'mychat.sqlite';
  const target = 'mychat_u1.sqlite';

  group('adoptLegacyDatabase', () {
    test('ينقل الملف الرئيسي والمرافقات إلى حساب الهدف', () {
      write(legacy, 'main');
      write('$legacy-wal', 'wal');
      write('$legacy-shm', 'shm');
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: target), isTrue);

      expect(read(target), 'main');
      expect(read('$target-wal'), 'wal');
      expect(read('$target-shm'), 'shm');
      expect(f(legacy).existsSync(), isFalse);
      expect(f('$legacy-wal').existsSync(), isFalse);
    });

    test('لا يتبنّى إن كان للحساب قاعدته أصلًا (ولا يمس القديمة)', () {
      write(legacy, 'old');
      write(target, 'mine');
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: target), isFalse);
      expect(read(target), 'mine');
      expect(read(legacy), 'old');
    });

    test('لا يتبنّى إن كانت للحساب نسخة ترحيل جارية (.bak)', () {
      write(legacy, 'old');
      write('$target.bak', 'bak');
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: target), isFalse);
      expect(f(target).existsSync(), isFalse);
    });

    test('لا ملف قديم: لا شيء', () {
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: target), isFalse);
      expect(f(target).existsSync(), isFalse);
    });

    test('ترحيل تشفير قديم منقطع (.bak فقط): يُنقل ليُستردّ باسم الحساب', () {
      write('$legacy.bak', 'bak');
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: target), isTrue);
      expect(read('$target.bak'), 'bak');
    });

    test('أول حساب يتبنّى والثاني لا يرى بيانات الأول', () {
      write(legacy, 'first-user-data');
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: 'mychat_u1.sqlite'), isTrue);
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: 'mychat_u2.sqlite'), isFalse);
      expect(f('mychat_u2.sqlite').existsSync(), isFalse);
      expect(read('mychat_u1.sqlite'), 'first-user-data');
    });

    test('انقطاع بعد نقل المرافقات: يُستأنف عند المحاولة التالية', () {
      write(legacy, 'main');
      write('$target-wal', 'wal'); // نُقل المرفق ثم انقطع قبل الرئيسي
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: target), isTrue);
      expect(read(target), 'main');
      expect(read('$target-wal'), 'wal');
    });

    test('الاسم نفسه: لا شيء', () {
      write(legacy, 'x');
      expect(adoptLegacyDatabase(dir.path, legacyName: legacy, targetName: legacy), isFalse);
      expect(read(legacy), 'x');
    });
  });

  group('deleteDatabaseFiles', () {
    test('يحذف الملف ومرافقاته فقط', () {
      for (final s in ['', '-wal', '-shm', '-journal', '.enc', '.bak']) {
        write('$target$s', 'x');
      }
      write('mychat_u2.sqlite', 'other');
      deleteDatabaseFiles(dir.path, target);
      for (final s in ['', '-wal', '-shm', '-journal', '.enc', '.bak']) {
        expect(f('$target$s').existsSync(), isFalse, reason: s);
      }
      expect(read('mychat_u2.sqlite'), 'other');
    });

    test('غير موجود: لا خطأ', () {
      deleteDatabaseFiles(dir.path, 'nope.sqlite');
    });
  });
}

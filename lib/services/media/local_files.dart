import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/media_rules.dart';

/// الوصول لملفات الجهاز (مفصول ليُختبر المنطق دون نظام ملفات حقيقي).
abstract class LocalFiles {
  Future<bool> exists(String path);
  Future<int> length(String path);
  Future<Uint8List> read(String path);

  /// يحفظ [bytes] في مجلد الوسائط الدائم ويعيد مساره.
  Future<String> save(String name, Uint8List bytes);

  /// ينسخ ملفًا مؤقتًا (من المنتقي/المسجّل) إلى مجلد الوسائط الدائم ويعيد المسار الجديد.
  Future<String> persist(String sourcePath, {String? name});
}

class IoLocalFiles implements LocalFiles {
  /// يحذف مجلد الوسائط كله (تسجيل الخروج مع مسح بيانات الجهاز).
  static Future<void> deleteAll() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(base.path, 'media'));
    if (await d.exists()) await d.delete(recursive: true);
  }

  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(base.path, 'media'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// مسار فريد حتى لا يطغى ملف على آخر بنفس الاسم.
  Future<File> _unique(String name) async {
    final dir = await _dir();
    final safe = MediaRules.safeFileName(name);
    final prefix = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return File(p.join(dir.path, '${prefix}_$safe'));
  }

  @override
  Future<bool> exists(String path) => File(path).exists();

  @override
  Future<int> length(String path) => File(path).length();

  @override
  Future<Uint8List> read(String path) => File(path).readAsBytes();

  @override
  Future<String> save(String name, Uint8List bytes) async {
    final f = await _unique(name);
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  }

  @override
  Future<String> persist(String sourcePath, {String? name}) async {
    final f = await _unique(name ?? p.basename(sourcePath));
    await File(sourcePath).copy(f.path);
    return f.path;
  }
}

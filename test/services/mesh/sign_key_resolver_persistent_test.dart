import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/services/mesh/sign_key_cache.dart';
import 'package:mychat/services/mesh/sign_key_resolver.dart';

import '../../helpers/fakes.dart';

class _MemCache implements SignKeyCache {
  final map = <String, Uint8List>{};
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<Uint8List?> read(String uid) async {
    if (failReads) throw Exception('read');
    return map[uid];
  }

  @override
  Future<void> write(String uid, Uint8List key) async {
    if (failWrites) throw Exception('write');
    map[uid] = key;
  }
}

AppUser _user(String uid, Uint8List key) => AppUser(
      uid: uid,
      displayName: uid,
      phone: '+966500000000',
      publicKey: 'pk',
      signPublicKey: base64Encode(key),
    );

void main() {
  final key = Uint8List.fromList(List.filled(32, 5));
  late FakeUserDirectory dir;
  late _MemCache cache;

  setUp(() {
    dir = FakeUserDirectory()..byUid['bob'] = _user('bob', key);
    cache = _MemCache();
  });

  test('الجلب الناجح يُحفظ في التخزين الدائم', () async {
    await SignKeyResolver(dir, persistent: cache).resolve('bob');
    expect(cache.map['bob'], key);
  });

  test('بعد إعادة التشغيل (مُحلّل جديد) وبلا إنترنت: يُستخدم المحفوظ', () async {
    await SignKeyResolver(dir, persistent: cache).resolve('bob');
    dir.offline = true;
    expect(await SignKeyResolver(dir, persistent: cache).resolve('bob'), key);
  });

  test('بلا إنترنت ولا محفوظ: null', () async {
    dir.offline = true;
    expect(await SignKeyResolver(dir, persistent: cache).resolve('bob'), isNull);
  });

  test('الدليل يتقدّم على المحفوظ عند توفر الإنترنت (مفتاح متغيّر)', () async {
    cache.map['bob'] = Uint8List.fromList(List.filled(32, 1));
    expect(await SignKeyResolver(dir, persistent: cache).resolve('bob'), key);
    expect(cache.map['bob'], key);
  });

  test('فشل قراءة أو كتابة التخزين لا يُسقط التحقق', () async {
    cache.failWrites = true;
    expect(await SignKeyResolver(dir, persistent: cache).resolve('bob'), key);

    dir.offline = true;
    cache.failReads = true;
    expect(await SignKeyResolver(dir, persistent: cache).resolve('bob'), isNull);
  });

  test('مستخدم محذوف من الدليل لا يُستعاد من المحفوظ', () async {
    cache.map['ghost'] = key;
    expect(await SignKeyResolver(dir, persistent: cache).resolve('ghost'), isNull);
  });
}

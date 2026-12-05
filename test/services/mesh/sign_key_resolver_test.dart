import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/services/mesh/sign_key_resolver.dart';

import '../../helpers/fakes.dart';

class _CountingDir extends FakeUserDirectory {
  int fetches = 0;

  @override
  Future<AppUser?> fetch(String uid) {
    fetches++;
    return super.fetch(uid);
  }
}

AppUser _user(String uid, String signKey) =>
    AppUser(uid: uid, displayName: uid, phone: '+966500000000', publicKey: 'pk', signPublicKey: signKey);

void main() {
  final key = Uint8List.fromList(List.filled(32, 5));
  late _CountingDir dir;
  late DateTime now;
  late SignKeyResolver resolver;

  setUp(() {
    dir = _CountingDir()..byUid['bob'] = _user('bob', base64Encode(key));
    now = DateTime(2026, 12, 5, 12);
    resolver = SignKeyResolver(dir, now: () => now);
  });

  test('يجلب المفتاح ويفكّ ترميزه', () async {
    expect(await resolver.resolve('bob'), key);
  });

  test('الاستدعاء الثاني ضمن المدة من الذاكرة', () async {
    await resolver.resolve('bob');
    await resolver.resolve('bob');
    expect(dir.fetches, 1);
  });

  test('بعد انتهاء المدة يجلب من جديد ويلتقط المفتاح المتغيّر', () async {
    await resolver.resolve('bob');
    final newKey = Uint8List.fromList(List.filled(32, 9));
    dir.byUid['bob'] = _user('bob', base64Encode(newKey));
    now = now.add(const Duration(minutes: 16));
    expect(await resolver.resolve('bob'), newKey);
    expect(dir.fetches, 2);
  });

  test('فشل الشبكة بعد انتهاء المدة يُبقي آخر مفتاح معروف', () async {
    await resolver.resolve('bob');
    now = now.add(const Duration(hours: 1));
    dir.offline = true;
    expect(await resolver.resolve('bob'), key);
  });

  test('فشل الشبكة بلا نسخة محفوظة يعيد null', () async {
    dir.offline = true;
    expect(await resolver.resolve('bob'), isNull);
  });

  test('مستخدم غير موجود يعيد null', () async {
    expect(await resolver.resolve('nobody'), isNull);
  });

  test('مستخدم بلا مفتاح توقيع يعيد null ولا يُخزَّن', () async {
    dir.byUid['carol'] = _user('carol', '');
    expect(await resolver.resolve('carol'), isNull);
    dir.byUid['carol'] = _user('carol', base64Encode(key));
    expect(await resolver.resolve('carol'), key);
  });

  test('مفتاح بترميز تالف يعيد null', () async {
    dir.byUid['dave'] = _user('dave', '%%%');
    expect(await resolver.resolve('dave'), isNull);
  });
}

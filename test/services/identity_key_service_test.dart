import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/crypto/identity_key_service.dart';
import 'package:mychat/services/crypto/key_pair_generator.dart';
import 'package:mychat/services/crypto/key_value_store.dart';

class _MemStore implements KeyValueStore {
  final map = <String, String>{};
  bool failReads = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw Exception('تالف');
    return map[key];
  }

  @override
  Future<void> write(String key, String value) async => map[key] = value;

  @override
  Future<void> delete(String key) async => map.remove(key);
}

class _CountingGen implements KeyPairGenerator {
  int calls = 0;

  @override
  Future<RawKeyPair> generate() async {
    calls++;
    return RawKeyPair(
      publicKey: Uint8List.fromList(List.filled(32, calls)),
      secretKey: Uint8List.fromList(List.filled(32, 100 + calls)),
    );
  }
}

void main() {
  late _MemStore store;
  late _CountingGen gen;
  late IdentityKeyService svc;

  setUp(() {
    store = _MemStore();
    gen = _CountingGen();
    svc = IdentityKeyService(gen, store);
  });

  test('يولّد مرة واحدة ويعيد نفس المفتاح العام لاحقًا', () async {
    final a = await svc.ensurePublicKey();
    final b = await svc.ensurePublicKey();
    expect(a, b);
    expect(gen.calls, 1);
    expect(base64Decode(a), List.filled(32, 1));
  });

  test('المفتاح الخاص يُحفظ ويُقرأ', () async {
    await svc.ensurePublicKey();
    expect(await svc.readSecretKey(), List.filled(32, 101));
  });

  test('استدعاءان متزامنان لا يولّدان زوجين', () async {
    final r = await Future.wait([svc.ensurePublicKey(), svc.ensurePublicKey()]);
    expect(r[0], r[1]);
    expect(gen.calls, 1);
  });

  test('غياب الخاص (مع وجود العام) يعيد التوليد', () async {
    await svc.ensurePublicKey();
    store.map.remove(IdentityKeyService.secretKeyKey);
    await svc.ensurePublicKey();
    expect(gen.calls, 2);
  });

  test('قراءة تالفة تُعامل كغياب ولا تُسقط', () async {
    store.failReads = true;
    final pub = await svc.ensurePublicKey();
    expect(pub, isNotEmpty);
    expect(gen.calls, 1);
  });

  test('clear يمسح الزوج', () async {
    await svc.ensurePublicKey();
    await svc.clear();
    expect(await svc.readSecretKey(), isNull);
    await svc.ensurePublicKey();
    expect(gen.calls, 2);
  });
}

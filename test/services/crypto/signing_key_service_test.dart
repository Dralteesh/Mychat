import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/crypto/signing_key_service.dart';

import 'fake_signature_algorithm.dart';

void main() {
  late MemKeyStore store;
  late FakeSignatureAlgorithm algo;
  late SigningKeyService svc;

  setUp(() {
    store = MemKeyStore();
    algo = FakeSignatureAlgorithm();
    svc = SigningKeyService(algo, store);
  });

  test('يولّد مرة واحدة ويعيد نفس المفتاح العام لاحقًا', () async {
    final a = await svc.ensurePublicKey();
    final b = await svc.ensurePublicKey();
    expect(a, b);
    expect(algo.generated, 1);
    expect(base64Decode(a).length, 32);
  });

  test('المفتاح الخاص يُحفظ ويُقرأ', () async {
    expect(await svc.readSecretKey(), isNull);
    await svc.ensurePublicKey();
    expect(await svc.readSecretKey(), List.filled(64, 1));
  });

  test('استدعاءان متزامنان لا يولّدان زوجين', () async {
    final r = await Future.wait([svc.ensurePublicKey(), svc.ensurePublicKey()]);
    expect(r[0], r[1]);
    expect(algo.generated, 1);
  });

  test('غياب الخاص (مع وجود العام) يعيد التوليد', () async {
    await svc.ensurePublicKey();
    store.map.remove(SigningKeyService.secretKeyKey);
    await svc.ensurePublicKey();
    expect(algo.generated, 2);
  });

  test('قراءة تالفة تُعامل كغياب ولا تُسقط', () async {
    store.failReads = true;
    expect(await svc.readSecretKey(), isNull);
    expect(await svc.ensurePublicKey(), isNotEmpty);
    expect(algo.generated, 1);
  });

  test('قيمة خاصة بترميز تالف تعيد null', () async {
    store.map[SigningKeyService.secretKeyKey] = '%%%';
    expect(await svc.readSecretKey(), isNull);
  });

  test('clear يمسح الزوج', () async {
    await svc.ensurePublicKey();
    await svc.clear();
    expect(await svc.readSecretKey(), isNull);
    await svc.ensurePublicKey();
    expect(algo.generated, 2);
  });

  test('مفتاح التوقيع منفصل عن مفتاح الهوية في التخزين', () {
    expect(SigningKeyService.publicKeyKey, isNot('identity.publicKey'));
    expect(SigningKeyService.secretKeyKey, isNot('identity.secretKey'));
  });
}

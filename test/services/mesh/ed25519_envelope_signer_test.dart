import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/services/crypto/signing_key_service.dart';
import 'package:mychat/services/mesh/ed25519_envelope_signer.dart';
import 'package:mychat/services/mesh/mesh_envelope.dart';
import 'package:mychat/services/mesh/sign_key_resolver.dart';

import '../../helpers/fakes.dart';
import '../crypto/fake_signature_algorithm.dart';

void main() {
  late FakeSignatureAlgorithm algo;
  late FakeUserDirectory dir;
  late SigningKeyService aliceKeys;
  late Ed25519EnvelopeSigner alice;

  Ed25519EnvelopeSigner signerFor(SigningKeyService keys) =>
      Ed25519EnvelopeSigner(algorithm: algo, keys: keys, resolver: SignKeyResolver(dir));

  Future<void> publish(String uid, SigningKeyService keys) async {
    dir.byUid[uid] = AppUser(
      uid: uid,
      displayName: uid,
      phone: '+966500000000',
      publicKey: 'pk',
      signPublicKey: await keys.ensurePublicKey(),
    );
  }

  MeshEnvelope envelope() => MeshEnvelope.message(
        id: 'm1',
        from: 'alice',
        to: 'bob',
        at: DateTime.fromMillisecondsSinceEpoch(1000),
        nonce: 'n',
        ciphertext: 'c',
      );

  setUp(() async {
    algo = FakeSignatureAlgorithm();
    dir = FakeUserDirectory();
    aliceKeys = SigningKeyService(algo, MemKeyStore());
    alice = signerFor(aliceKeys);
    await publish('alice', aliceKeys);
  });

  test('توقيع ثم تحقق ناجح', () async {
    final env = envelope();
    final sig = await alice.sign(env.signingBytes());
    expect(await alice.verify(signerUid: 'alice', data: env.signingBytes(), signature: sig), isTrue);
  });

  test('sign يولّد مفتاح التوقيع إن لم يوجد', () async {
    final keys = SigningKeyService(algo, MemKeyStore());
    final s = signerFor(keys);
    final sig = await s.sign(Uint8List.fromList([1, 2, 3]));
    expect(sig, isNotEmpty);
    expect(await keys.readSecretKey(), isNotNull);
  });

  test('تغيير حقل موقَّع (ciphertext) يُبطل التحقق', () async {
    final env = envelope();
    final sig = await alice.sign(env.signingBytes());
    final tampered = MeshEnvelope.message(
      id: 'm1',
      from: 'alice',
      to: 'bob',
      at: DateTime.fromMillisecondsSinceEpoch(1000),
      nonce: 'n',
      ciphertext: 'EVIL',
    );
    expect(await alice.verify(signerUid: 'alice', data: tampered.signingBytes(), signature: sig), isFalse);
  });

  test('إنقاص ttl وزيادة hop من وسيط لا يُبطل التوقيع', () async {
    final env = envelope();
    final sig = await alice.sign(env.signingBytes());
    final relayed = env.withSig(sig).forwarded();
    expect(await alice.verify(signerUid: 'alice', data: relayed.signingBytes(), signature: sig), isTrue);
  });

  test('توقيع مستخدم آخر لا يُقبل باسم alice', () async {
    final mallory = SigningKeyService(algo, MemKeyStore());
    final forged = await signerFor(mallory).sign(envelope().signingBytes());
    expect(await alice.verify(signerUid: 'alice', data: envelope().signingBytes(), signature: forged), isFalse);
  });

  test('موقّع غير معروف أو بلا مفتاح منشور يفشل', () async {
    final sig = await alice.sign(envelope().signingBytes());
    expect(await alice.verify(signerUid: 'ghost', data: envelope().signingBytes(), signature: sig), isFalse);
  });

  test('توقيع بترميز تالف أو بطول خاطئ يعيد false ولا يرمي', () async {
    final data = envelope().signingBytes();
    expect(await alice.verify(signerUid: 'alice', data: data, signature: '%%%'), isFalse);
    expect(await alice.verify(signerUid: 'alice', data: data, signature: base64Encode([1, 2, 3])), isFalse);
    expect(await alice.verify(signerUid: 'alice', data: data, signature: ''), isFalse);
  });

  test('الدليل غير متاح ولا نسخة محفوظة: يفشل بأمان', () async {
    final sig = await alice.sign(envelope().signingBytes());
    final bobSigner = Ed25519EnvelopeSigner(
      algorithm: algo,
      keys: SigningKeyService(algo, MemKeyStore()),
      resolver: SignKeyResolver(dir..offline = true),
    );
    expect(await bobSigner.verify(signerUid: 'alice', data: envelope().signingBytes(), signature: sig), isFalse);
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/crypto/group_message_cipher.dart';

import '../helpers/fakes.dart';

void main() {
  // المرسل alice (مفتاحها pkA). الأعضاء: bob (pkB) وcarol (pkC).
  final alice = GroupMessageCipher(envelopes: FakeCipher('pkA'), body: FakeFileCipher());
  GroupMessageCipher forMember(String key) => GroupMessageCipher(envelopes: FakeCipher(key), body: FakeFileCipher());

  Future<GroupEncrypted> send(String text) =>
      alice.encrypt(plaintext: text, memberPublicKeys: {'bob': 'pkB', 'carol': 'pkC'});

  test('كل عضو يفك الرسالة بغلافه', () async {
    final e = await send('أهلًا بالجميع');
    for (final m in [('bob', 'pkB'), ('carol', 'pkC')]) {
      final plain = await forMember(m.$2).decrypt(
        ciphertext: e.ciphertext,
        keyEnvelopes: e.keyEnvelopes,
        myUid: m.$1,
        senderPublicKey: 'pkA',
      );
      expect(plain, 'أهلًا بالجميع');
    }
  });

  test('غلاف لكل عضو بالصيغة nonce:cipher', () async {
    final e = await send('سرّي');
    expect(e.keyEnvelopes.keys.toSet(), {'bob', 'carol'});
    expect(e.keyEnvelopes.values.every((v) => v.contains(':')), isTrue);
  });

  test('غير العضو (بلا غلاف) يُرفض', () async {
    final e = await send('x');
    expect(
      () => forMember('pkD').decrypt(ciphertext: e.ciphertext, keyEnvelopes: e.keyEnvelopes, myUid: 'dave', senderPublicKey: 'pkA'),
      throwsA(isA<GroupCipherException>().having((x) => x.error, 'error', GroupCipherError.noEnvelope)),
    );
  });

  test('مفتاح مرسل خاطئ يفشل (لا انتحال)', () async {
    final e = await send('x');
    expect(
      () => forMember('pkB').decrypt(ciphertext: e.ciphertext, keyEnvelopes: e.keyEnvelopes, myUid: 'bob', senderPublicKey: 'pkEvil'),
      throwsA(isA<GroupCipherException>().having((x) => x.error, 'error', GroupCipherError.decryptFailed)),
    );
  });

  test('نص مشفّر معدّل يفشل', () async {
    final e = await send('x');
    final bytes = base64Decode(e.ciphertext)..[0] ^= 0xFF;
    expect(
      () => forMember('pkB').decrypt(
        ciphertext: base64Encode(bytes),
        keyEnvelopes: e.keyEnvelopes,
        myUid: 'bob',
        senderPublicKey: 'pkA',
      ),
      throwsA(isA<GroupCipherException>().having((x) => x.error, 'error', GroupCipherError.decryptFailed)),
    );
  });

  test('غلاف فاسد الصيغة', () async {
    final e = await send('x');
    for (final bad in ['', 'nocolon', ':abc', 'abc:']) {
      expect(
        () => forMember('pkB').decrypt(ciphertext: e.ciphertext, keyEnvelopes: {'bob': bad}, myUid: 'bob', senderPublicKey: 'pkA'),
        throwsA(isA<GroupCipherException>().having((x) => x.error, 'error', GroupCipherError.badEnvelope)),
        reason: 'envelope="$bad"',
      );
    }
  });

  test('عضو بلا مفتاح عام يُتخطّى ويُسجَّل', () async {
    final e = await alice.encrypt(plaintext: 'x', memberPublicKeys: {'bob': 'pkB', 'newbie': ''});
    expect(e.keyEnvelopes.keys, ['bob']);
    expect(e.skippedUids, ['newbie']);
  });

  test('لا مستلمين صالحين: خطأ', () async {
    expect(
      () => alice.encrypt(plaintext: 'x', memberPublicKeys: {'a': '', 'b': ''}),
      throwsA(isA<GroupCipherException>().having((x) => x.error, 'error', GroupCipherError.noRecipients)),
    );
    expect(
      () => alice.encrypt(plaintext: 'x', memberPublicKeys: {}),
      throwsA(isA<GroupCipherException>()),
    );
  });

  test('المرسل يستطيع فك رسالته إن أدرج نفسه', () async {
    final e = await alice.encrypt(plaintext: 'لي', memberPublicKeys: {'alice': 'pkA', 'bob': 'pkB'});
    // غلاف المرسل لنفسه: FakeCipher يطلب اتجاه "pkA->pkA" فنفكّه بمفتاحه كمرسل ومستلم.
    final plain = await alice.decrypt(
      ciphertext: e.ciphertext,
      keyEnvelopes: e.keyEnvelopes,
      myUid: 'alice',
      senderPublicKey: 'pkA',
    );
    expect(plain, 'لي');
  });
}

import 'dart:convert';
import 'dart:typed_data';

import '../media/file_cipher.dart';
import 'message_cipher.dart';

/// رسالة جماعية مشفّرة: النص بمفتاح عشوائي واحد، والمفتاح مغلَّف لكل عضو على حدة.
class GroupEncrypted {
  const GroupEncrypted({required this.ciphertext, required this.keyEnvelopes, this.skippedUids = const []});

  /// base64 لـ nonce + النص المشفّر (الـnonce مضمَّن في البداية).
  final String ciphertext;

  /// uid ← "nonceB64:cipherB64" لمفتاح الرسالة مشفّرًا بـcrypto_box لذلك العضو.
  final Map<String, String> keyEnvelopes;

  /// أعضاء لم يُنشأ لهم غلاف لعدم وجود مفتاح عام لديهم.
  final List<String> skippedUids;
}

enum GroupCipherError { noRecipients, noEnvelope, badEnvelope, decryptFailed }

class GroupCipherException implements Exception {
  const GroupCipherException(this.error);
  final GroupCipherError error;

  @override
  String toString() => 'GroupCipherException($error)';
}

/// تشفير الرسائل الجماعية (E2EE) فوق [MessageCipher] (تغليف المفتاح) و[FileCipher] (تشفير النص).
/// المرسل يُدرج نفسه في [memberPublicKeys] إن أراد أن يفك رسائله على جهاز آخر لاحقًا.
class GroupMessageCipher {
  GroupMessageCipher({required MessageCipher envelopes, required FileCipher body})
      : _envelopes = envelopes,
        _body = body;

  final MessageCipher _envelopes;
  final FileCipher _body;

  /// [memberPublicKeys]: uid ← المفتاح العام (base64). الفارغ يُتخطّى ويُسجَّل في skippedUids.
  Future<GroupEncrypted> encrypt({
    required String plaintext,
    required Map<String, String> memberPublicKeys,
  }) async {
    final recipients = {
      for (final e in memberPublicKeys.entries)
        if (e.value.isNotEmpty) e.key: e.value,
    };
    if (recipients.isEmpty) throw const GroupCipherException(GroupCipherError.noRecipients);

    final enc = await _body.encrypt(Uint8List.fromList(utf8.encode(plaintext)));
    final envelopes = <String, String>{};
    for (final r in recipients.entries) {
      final sealed = await _envelopes.encrypt(plaintext: enc.key, recipientPublicKey: r.value);
      envelopes[r.key] = '${sealed.nonce}:${sealed.ciphertext}';
    }
    return GroupEncrypted(
      ciphertext: base64Encode(enc.bytes),
      keyEnvelopes: envelopes,
      skippedUids: [
        for (final e in memberPublicKeys.entries)
          if (e.value.isEmpty) e.key,
      ],
    );
  }

  /// يرمي [GroupCipherException] عند غياب الغلاف أو فساده أو فشل الفك.
  Future<String> decrypt({
    required String ciphertext,
    required Map<String, String> keyEnvelopes,
    required String myUid,
    required String senderPublicKey,
  }) async {
    final envelope = keyEnvelopes[myUid];
    if (envelope == null) throw const GroupCipherException(GroupCipherError.noEnvelope);
    final sep = envelope.indexOf(':');
    if (sep <= 0 || sep == envelope.length - 1) throw const GroupCipherException(GroupCipherError.badEnvelope);

    try {
      final key = await _envelopes.decrypt(
        payload: EncryptedPayload(nonce: envelope.substring(0, sep), ciphertext: envelope.substring(sep + 1)),
        senderPublicKey: senderPublicKey,
      );
      final plain = await _body.decrypt(base64Decode(ciphertext), key: key);
      return utf8.decode(plain);
    } on GroupCipherException {
      rethrow;
    } catch (_) {
      throw const GroupCipherException(GroupCipherError.decryptFailed);
    }
  }
}

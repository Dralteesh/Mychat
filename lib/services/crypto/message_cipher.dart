class EncryptedPayload {
  const EncryptedPayload({required this.ciphertext, required this.nonce});

  /// base64
  final String ciphertext;
  final String nonce;
}

/// تشفير نص الرسالة بين طرفين (E2EE). التنفيذ الحقيقي: SodiumMessageCipher.
abstract class MessageCipher {
  Future<EncryptedPayload> encrypt({required String plaintext, required String recipientPublicKey});

  /// يرمي إن فشل فك التشفير (مفتاح خاطئ أو بيانات معدّلة).
  Future<String> decrypt({required EncryptedPayload payload, required String senderPublicKey});
}

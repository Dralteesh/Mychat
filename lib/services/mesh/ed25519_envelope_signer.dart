import 'dart:convert';
import 'dart:typed_data';

import '../crypto/signature_algorithm.dart';
import '../crypto/signing_key_service.dart';
import 'envelope_signer.dart';
import 'sign_key_resolver.dart';

/// توقيع الظروف بـEd25519. التوقيع base64. الإخفاق في التحقق يعيد false ولا يرمي.
class Ed25519EnvelopeSigner implements EnvelopeSigner {
  Ed25519EnvelopeSigner({
    required SignatureAlgorithm algorithm,
    required SigningKeyService keys,
    required SignKeyResolver resolver,
  })  : _algorithm = algorithm,
        _keys = keys,
        _resolver = resolver;

  final SignatureAlgorithm _algorithm;
  final SigningKeyService _keys;
  final SignKeyResolver _resolver;

  @override
  Future<String> sign(Uint8List data) async {
    await _keys.ensurePublicKey();
    final secret = await _keys.readSecretKey();
    if (secret == null) throw StateError('مفتاح التوقيع غير موجود');
    return base64Encode(await _algorithm.sign(data, secret));
  }

  @override
  Future<bool> verify({required String signerUid, required Uint8List data, required String signature}) async {
    final Uint8List sig;
    try {
      sig = base64Decode(signature);
    } catch (_) {
      return false;
    }
    final key = await _resolver.resolve(signerUid);
    if (key == null) return false;
    return _algorithm.verify(data, sig, key);
  }
}

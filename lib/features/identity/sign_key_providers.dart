import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/local/drift_sign_key_cache.dart';
import '../../domain/entities/connection_status.dart';
import '../../services/crypto/key_value_store.dart';
import '../../services/crypto/sign_key_publisher.dart';
import '../../services/crypto/signature_algorithm.dart';
import '../../services/crypto/signing_key_service.dart';
import '../../services/mesh/ed25519_envelope_signer.dart';
import '../../services/mesh/envelope_signer.dart';
import '../../services/mesh/sign_key_resolver.dart';
import '../chats/chat_providers.dart' show myUidProvider, userDirectoryProvider;
import '../connectivity/connection_status_provider.dart';
import '../profile/profile_done_controller.dart';

final signatureAlgorithmProvider = Provider<SignatureAlgorithm>((ref) => SodiumEd25519());

final signingKeyServiceProvider = Provider<SigningKeyService>(
  (ref) => SigningKeyService(ref.watch(signatureAlgorithmProvider), SecureKeyValueStore()),
);

/// موقِّع ظروف الـMesh. يحتاج Firebase (الدليل) لجلب مفاتيح التحقق.
final envelopeSignerProvider = Provider<EnvelopeSigner>((ref) {
  return Ed25519EnvelopeSigner(
    algorithm: ref.watch(signatureAlgorithmProvider),
    keys: ref.watch(signingKeyServiceProvider),
    resolver: SignKeyResolver(
      ref.watch(userDirectoryProvider),
      persistent: DriftSignKeyCache(ref.watch(databaseProvider)),
    ),
  );
});

/// ينشر مفتاح التحقق لمستخدم مسجّل أكمل ملفه، ويعيد المحاولة عند عودة الإنترنت.
final signKeyPublisherProvider = Provider<SignKeyPublisher?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final uid = ref.watch(myUidProvider);
  if (uid == null) return null;
  if (!ref.watch(profileDoneProvider.select((s) => s.contains(uid)))) return null;

  final publisher = SignKeyPublisher(
    uid: uid,
    keys: ref.watch(signingKeyServiceProvider),
    profiles: ref.watch(profileRepositoryProvider),
  );
  ref.listen<ConnectionStatus>(connectionStatusProvider, (prev, next) {
    if (next == ConnectionStatus.online && prev != ConnectionStatus.online) {
      unawaited(publisher.publishIfNeeded());
    }
  });
  unawaited(publisher.publishIfNeeded());
  return publisher;
});

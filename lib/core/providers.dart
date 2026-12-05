import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local/database.dart';
import '../data/local/encrypted_connection.dart';
import '../data/local/drift_mesh_store.dart';
import '../data/remote/firebase_auth_gateway.dart';
import '../data/remote/firestore_profile_repository.dart';
import '../data/remote/unavailable_auth_gateway.dart';
import '../domain/repositories/auth_gateway.dart';
import '../domain/repositories/profile_repository.dart';
import '../services/crypto/identity_key_service.dart';
import '../services/crypto/key_pair_generator.dart';
import '../services/crypto/key_value_store.dart';
import '../services/privacy/db_key_service.dart';
import '../services/mesh/mesh_store.dart';

/// يُمرَّر في main عبر override بعد تحميله.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override في main'));

/// هل نجحت تهيئة Firebase؟ يُمرَّر في main.
final firebaseReadyProvider = Provider<bool>((ref) => false);

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(openEncryptedAppDatabase(DbKeyService(SecureKeyValueStore())));
  ref.onDispose(db.close);
  return db;
});

/// تخزين الـMesh الدائم (seen_messages + mesh_relay_queue).
final meshStoreProvider = Provider<MeshStore>((ref) => DriftMeshStore(ref.watch(databaseProvider)));

// ── الهوية (المرحلة 2) ──

final authGatewayProvider = Provider<AuthGateway>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirebaseAuthGateway() : const UnavailableAuthGateway();
});

/// uid الحالي (null = غير مسجّل). في الوضع المحلي يصدر null مباشرة.
final authUidProvider = StreamProvider<String?>((ref) => ref.watch(authGatewayProvider).uidChanges());

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  if (!ref.watch(firebaseReadyProvider)) {
    throw StateError('Firebase غير مهيّأ: لا يمكن حفظ الملف الشخصي.');
  }
  return FirestoreProfileRepository();
});

final identityKeyServiceProvider = Provider<IdentityKeyService>(
  (ref) => IdentityKeyService(SodiumKeyPairGenerator(), SecureKeyValueStore()),
);

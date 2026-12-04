import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/auth_gateway.dart';
import '../../domain/repositories/profile_repository.dart';
import '../../domain/validators/input_validators.dart';
import '../../services/crypto/identity_key_service.dart';
import 'profile_done_controller.dart';

enum ProfileError { invalidName, notSignedIn, failed }

class ProfileSetupState extends Equatable {
  const ProfileSetupState({this.busy = false, this.error});

  final bool busy;
  final ProfileError? error;

  @override
  List<Object?> get props => [busy, error];
}

class ProfileSetupController extends StateNotifier<ProfileSetupState> {
  ProfileSetupController({
    required AuthGateway auth,
    required ProfileRepository profiles,
    required IdentityKeyService keys,
    required Future<void> Function(String uid) markDone,
  })  : _auth = auth,
        _profiles = profiles,
        _keys = keys,
        _markDone = markDone,
        super(const ProfileSetupState());

  final AuthGateway _auth;
  final ProfileRepository _profiles;
  final IdentityKeyService _keys;
  final Future<void> Function(String uid) _markDone;

  /// ملف موجود مسبقًا (مثلًا بعد إعادة التثبيت) لتعبئة الحقول. يتجاهل الأخطاء.
  Future<AppUser?> loadExisting() async {
    final uid = _auth.currentUid;
    if (uid == null) return null;
    try {
      return await _profiles.fetch(uid);
    } catch (_) {
      return null;
    }
  }

  /// يعيد true عند النجاح؛ بعدها يُحدَّث ملف "اكتمل الملف" فينتقل الموجِّه.
  Future<bool> submit({required String name, String about = ''}) async {
    if (state.busy) return false;
    final displayName = InputValidators.normalizeDisplayName(name);
    if (displayName == null) {
      state = const ProfileSetupState(error: ProfileError.invalidName);
      return false;
    }
    final uid = _auth.currentUid;
    final phone = _auth.currentPhone;
    if (uid == null || phone == null) {
      state = const ProfileSetupState(error: ProfileError.notSignedIn);
      return false;
    }

    state = const ProfileSetupState(busy: true);
    try {
      final existing = await _profiles.fetch(uid);
      final publicKey = await _keys.ensurePublicKey();
      final user = AppUser(
        uid: uid,
        displayName: displayName,
        phone: phone,
        publicKey: publicKey,
        photoUrl: existing?.photoUrl,
        about: InputValidators.normalizeAbout(about),
      );
      await _profiles.save(user, isNew: existing == null);
      await _markDone(uid);
      if (mounted) state = const ProfileSetupState();
      return true;
    } catch (_) {
      if (mounted) state = const ProfileSetupState(error: ProfileError.failed);
      return false;
    }
  }
}

final profileSetupControllerProvider = StateNotifierProvider.autoDispose<ProfileSetupController, ProfileSetupState>(
  (ref) => ProfileSetupController(
    auth: ref.watch(authGatewayProvider),
    profiles: ref.watch(profileRepositoryProvider),
    keys: ref.watch(identityKeyServiceProvider),
    markDone: ref.read(profileDoneProvider.notifier).markDone,
  ),
);

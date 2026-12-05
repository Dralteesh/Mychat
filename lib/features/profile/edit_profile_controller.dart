import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/auth_gateway.dart';
import '../../domain/repositories/profile_repository.dart';
import '../../domain/validators/input_validators.dart';
import '../chats/chat_providers.dart';
import 'profile_providers.dart';

enum EditProfileError { invalidName, notSignedIn, failed }

class EditProfileState extends Equatable {
  const EditProfileState({this.busy = false, this.error});

  final bool busy;
  final EditProfileError? error;

  @override
  List<Object?> get props => [busy, error];
}

/// تعديل الاسم والنبذة بعد الإعداد الأول. الهاتف والمفاتيح لا تُمس.
/// يحفظ في السحابة ثم يحدّث النسخة المحلية فتتغير الواجهة فورًا (وتعمل دون اتصال لاحقًا).
class EditProfileController extends StateNotifier<EditProfileState> {
  EditProfileController({
    required AuthGateway auth,
    required ProfileRepository profiles,
    required ProfileEditGateway editor,
    required Future<AppUser?> Function(String uid) readLocal,
    required Future<void> Function(AppUser user) writeLocal,
  })  : _auth = auth,
        _profiles = profiles,
        _editor = editor,
        _readLocal = readLocal,
        _writeLocal = writeLocal,
        super(const EditProfileState());

  final AuthGateway _auth;
  final ProfileRepository _profiles;
  final ProfileEditGateway _editor;
  final Future<AppUser?> Function(String uid) _readLocal;
  final Future<void> Function(AppUser user) _writeLocal;

  /// آخر نسخة معروفة من ملفي (أساس التعديل).
  AppUser? _current;

  /// يحمّل ملفي: السحابة أولًا (وتُخزَّن محليًا)، وإن فشلت فالنسخة المحلية. null إن لم يتوفر أي منهما.
  Future<AppUser?> load() async {
    final uid = _auth.currentUid;
    if (uid == null) return null;

    AppUser? local;
    try {
      local = await _readLocal(uid);
    } catch (_) {}

    AppUser? remote;
    try {
      remote = await _profiles.fetch(uid);
    } catch (_) {}

    if (remote != null) {
      try {
        await _writeLocal(remote);
      } catch (_) {}
    }
    return _current = remote ?? local;
  }

  /// يعيد true عند النجاح (أو عدم وجود تغيير).
  Future<bool> save({required String name, String about = ''}) async {
    if (state.busy) return false;
    final displayName = InputValidators.normalizeDisplayName(name);
    if (displayName == null) {
      state = const EditProfileState(error: EditProfileError.invalidName);
      return false;
    }
    final uid = _auth.currentUid;
    if (uid == null) {
      state = const EditProfileState(error: EditProfileError.notSignedIn);
      return false;
    }
    final newAbout = InputValidators.normalizeAbout(about);

    state = const EditProfileState(busy: true);
    try {
      final base = _current ?? await _profiles.fetch(uid);
      if (base == null) throw StateError('لا ملف لتعديله');
      if (base.displayName == displayName && base.about == newAbout) {
        _current = base;
        if (mounted) state = const EditProfileState();
        return true;
      }
      await _editor.updateFields(uid, displayName: displayName, about: newAbout);
      final updated = base.copyWith(displayName: displayName, about: newAbout);
      _current = updated;
      try {
        await _writeLocal(updated);
      } catch (_) {/* السحابة حُدِّثت؛ النسخة المحلية تُحدَّث عند التحميل التالي */}
      if (mounted) state = const EditProfileState();
      return true;
    } catch (_) {
      if (mounted) state = const EditProfileState(error: EditProfileError.failed);
      return false;
    }
  }
}

final editProfileControllerProvider = StateNotifierProvider.autoDispose<EditProfileController, EditProfileState>((ref) {
  final store = ref.watch(chatLocalStoreProvider);
  return EditProfileController(
    auth: ref.watch(authGatewayProvider),
    profiles: ref.watch(profileRepositoryProvider),
    editor: ref.watch(profileEditGatewayProvider),
    readLocal: store.getUser,
    writeLocal: store.upsertUser,
  );
});

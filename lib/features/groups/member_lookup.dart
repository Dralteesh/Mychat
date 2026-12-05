import '../../domain/entities/user.dart';
import '../../domain/repositories/user_directory.dart';
import '../../domain/validators/input_validators.dart';
import 'group_ui_error.dart';

/// بحث عن عضو برقم هاتفه (مشترك بين إنشاء المجموعة وإضافة أعضاء لاحقًا).
class MemberLookup {
  MemberLookup({
    required UserDirectory directory,
    required this.myUid,
    required Future<void> Function(AppUser) cacheUser,
  })  : _directory = directory,
        _cacheUser = cacheUser;

  final UserDirectory _directory;
  final String myUid;
  final Future<void> Function(AppUser) _cacheUser;

  /// [exclude]: معرّفات موجودة مسبقًا (تُرفض بـalreadyAdded). عند النجاح يُخزَّن المستخدم محليًا
  /// ليُعرض اسمه ويُستخدم مفتاحه العام عند الإرسال.
  Future<({AppUser? user, GroupUiError? error})> find(String rawPhone, {Set<String> exclude = const {}}) async {
    final phone = InputValidators.normalizePhone(rawPhone);
    if (phone == null) return (user: null, error: GroupUiError.invalidPhone);
    try {
      final user = await _directory.findByPhone(phone);
      if (user == null || user.publicKey.isEmpty) return (user: null, error: GroupUiError.userNotFound);
      if (user.uid == myUid) return (user: null, error: GroupUiError.self);
      if (exclude.contains(user.uid)) return (user: null, error: GroupUiError.alreadyAdded);
      await _cacheUser(user);
      return (user: user, error: null);
    } catch (_) {
      return (user: null, error: GroupUiError.network);
    }
  }
}

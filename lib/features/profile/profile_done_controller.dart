import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';

/// الحسابات (uid) التي أكملت إعداد الملف الشخصي على هذا الجهاز.
class ProfileDoneController extends StateNotifier<Set<String>> {
  ProfileDoneController(this._prefs) : super((_prefs.getStringList(_key) ?? const <String>[]).toSet());

  final SharedPreferences _prefs;
  static const _key = 'profile.doneUids';

  /// عند مسح بيانات الجهاز: كل الحسابات تعود لإعداد الملف الشخصي (تُولَّد مفاتيح جديدة).
  Future<void> clear() async {
    state = const <String>{};
    await _prefs.remove(_key);
  }

  Future<void> markDone(String uid) async {
    state = {...state, uid};
    await _prefs.setStringList(_key, state.toList());
  }
}

final profileDoneProvider = StateNotifierProvider<ProfileDoneController, Set<String>>(
  (ref) => ProfileDoneController(ref.watch(sharedPrefsProvider)),
);

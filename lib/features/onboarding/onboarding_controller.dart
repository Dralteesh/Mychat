import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';

/// هل أنهى المستخدم شاشة الترحيب؟ تُحفظ محليًا.
class OnboardingController extends StateNotifier<bool> {
  OnboardingController(this._prefs) : super(_prefs.getBool(_key) ?? false);

  final SharedPreferences _prefs;
  static const _key = 'onboarding.done';

  Future<void> complete() async {
    state = true;
    await _prefs.setBool(_key, true);
  }
}

final onboardingDoneProvider = StateNotifierProvider<OnboardingController, bool>(
  (ref) => OnboardingController(ref.watch(sharedPrefsProvider)),
);

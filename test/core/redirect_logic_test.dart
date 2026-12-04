import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/router/redirect_logic.dart';
import 'package:mychat/core/router/routes.dart';

String? r(
  String loc, {
  bool onboarding = true,
  bool firebase = true,
  bool loading = false,
  String? uid,
  bool profile = false,
}) =>
    computeRedirect(
      location: loc,
      onboardingDone: onboarding,
      firebaseReady: firebase,
      authLoading: loading,
      uid: uid,
      profileDone: profile,
    );

void main() {
  test('قبل الترحيب: كل شيء يذهب إلى الترحيب', () {
    expect(r(Routes.chats, onboarding: false), Routes.onboarding);
    expect(r(Routes.onboarding, onboarding: false), isNull);
  });

  test('بلا Firebase: وضع محلي، البوابات تعود إلى المحادثات', () {
    expect(r(Routes.chats, firebase: false), isNull);
    expect(r(Routes.login, firebase: false), Routes.chats);
    expect(r(Routes.onboarding, firebase: false), Routes.chats);
  });

  test('أثناء تحميل حالة الدخول: لا تغيير', () {
    expect(r(Routes.chats, loading: true), isNull);
  });

  test('غير مسجّل: إلى الدخول', () {
    expect(r(Routes.chats), Routes.login);
    expect(r(Routes.login), isNull);
  });

  test('مسجّل بلا ملف: إلى إعداد الملف', () {
    expect(r(Routes.chats, uid: 'u1'), Routes.profileSetup);
    expect(r(Routes.login, uid: 'u1'), Routes.profileSetup);
    expect(r(Routes.profileSetup, uid: 'u1'), isNull);
  });

  test('مسجّل مع ملف: يغادر البوابات ويبقى في التطبيق', () {
    expect(r(Routes.login, uid: 'u1', profile: true), Routes.chats);
    expect(r(Routes.profileSetup, uid: 'u1', profile: true), Routes.chats);
    expect(r(Routes.onboarding, uid: 'u1', profile: true), Routes.chats);
    expect(r(Routes.settings, uid: 'u1', profile: true), isNull);
    expect(r('/chat/abc', uid: 'u1', profile: true), isNull);
  });
}

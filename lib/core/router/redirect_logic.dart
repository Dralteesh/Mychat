import 'routes.dart';

/// منطق إعادة التوجيه خالص ليسهل اختباره.
///
/// الترتيب: ترحيب ← (إن كان Firebase جاهزًا) تسجيل دخول ← إعداد الملف ← التطبيق.
/// بلا Firebase يعمل التطبيق محليًا بعد الترحيب دون تسجيل دخول.
String? computeRedirect({
  required String location,
  required bool onboardingDone,
  required bool firebaseReady,
  required bool authLoading,
  required String? uid,
  required bool profileDone,
}) {
  const gate = {Routes.onboarding, Routes.login, Routes.profileSetup};

  if (!onboardingDone) return location == Routes.onboarding ? null : Routes.onboarding;
  if (!firebaseReady) return gate.contains(location) ? Routes.chats : null;
  if (authLoading) return null;
  if (uid == null) return location == Routes.login ? null : Routes.login;
  if (!profileDone) return location == Routes.profileSetup ? null : Routes.profileSetup;
  return gate.contains(location) ? Routes.chats : null;
}

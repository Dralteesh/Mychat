import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/onboarding/onboarding_controller.dart';
import 'package:mychat/features/profile/profile_done_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('الترحيب: افتراضيًا غير منتهٍ ويُحفظ بعد الإكمال', () async {
    final c = OnboardingController(prefs);
    expect(c.state, isFalse);
    await c.complete();
    expect(OnboardingController(prefs).state, isTrue);
  });

  test('اكتمال الملف يُحفظ لكل uid على حدة', () async {
    final c = ProfileDoneController(prefs);
    expect(c.state, isEmpty);
    await c.markDone('a');
    await c.markDone('b');
    final restored = ProfileDoneController(prefs);
    expect(restored.state, {'a', 'b'});
    expect(restored.state.contains('c'), isFalse);
  });
}

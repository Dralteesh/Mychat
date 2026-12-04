import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/settings/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('الإعدادات الافتراضية: نظام ولغة النظام', () {
    final c = SettingsController(prefs);
    expect(c.state.themeMode, ThemeMode.system);
    expect(c.state.locale, isNull);
  });

  test('الثيم واللغة يُحفظان ويُستعادان', () async {
    final c = SettingsController(prefs);
    await c.setThemeMode(ThemeMode.dark);
    await c.setLocale(const Locale('ar'));
    final restored = SettingsController(prefs);
    expect(restored.state.themeMode, ThemeMode.dark);
    expect(restored.state.locale, const Locale('ar'));
  });

  test('إعادة اللغة إلى النظام تمسح القيمة', () async {
    final c = SettingsController(prefs);
    await c.setLocale(const Locale('en'));
    await c.setLocale(null);
    expect(SettingsController(prefs).state.locale, isNull);
  });
}

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';

class AppSettings extends Equatable {
  const AppSettings({this.themeMode = ThemeMode.system, this.locale});

  final ThemeMode themeMode;

  /// null = لغة النظام.
  final Locale? locale;

  AppSettings copyWith({ThemeMode? themeMode, Locale? locale, bool clearLocale = false}) => AppSettings(
        themeMode: themeMode ?? this.themeMode,
        locale: clearLocale ? null : (locale ?? this.locale),
      );

  @override
  List<Object?> get props => [themeMode, locale];
}

class SettingsController extends StateNotifier<AppSettings> {
  SettingsController(this._prefs) : super(_load(_prefs));

  final SharedPreferences _prefs;
  static const _kTheme = 'settings.themeMode';
  static const _kLocale = 'settings.locale';

  static AppSettings _load(SharedPreferences prefs) {
    final theme = ThemeMode.values.firstWhere(
      (m) => m.name == prefs.getString(_kTheme),
      orElse: () => ThemeMode.system,
    );
    final code = prefs.getString(_kLocale);
    return AppSettings(themeMode: theme, locale: code == null ? null : Locale(code));
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _prefs.setString(_kTheme, mode.name);
  }

  /// [locale] = null يعيد لغة النظام.
  Future<void> setLocale(Locale? locale) async {
    state = locale == null ? state.copyWith(clearLocale: true) : state.copyWith(locale: locale);
    if (locale == null) {
      await _prefs.remove(_kLocale);
    } else {
      await _prefs.setString(_kLocale, locale.languageCode);
    }
  }
}

final settingsProvider = StateNotifierProvider<SettingsController, AppSettings>(
  (ref) => SettingsController(ref.watch(sharedPrefsProvider)),
);

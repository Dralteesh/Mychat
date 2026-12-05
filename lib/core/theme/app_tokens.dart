import 'package:flutter/material.dart';

/// مسافات موحّدة (لا أرقام عشوائية في الواجهات).
class Gaps {
  const Gaps._();
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

/// أنصاف أقطار موحّدة.
class Corners {
  const Corners._();
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const pill = 999.0;
}

class Sizes {
  const Sizes._();

  /// أدنى حجم لمس (إمكانية الوصول).
  static const minTouch = 48.0;
}

/// ألوان دلالية خارج ColorScheme (نجاح/تحذير/معلومة). الخطأ يبقى `colorScheme.error`.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.onWarning,
    required this.info,
    required this.onInfo,
  });

  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;
  final Color info;
  final Color onInfo;

  static const light = AppColors(
    success: Color(0xFF1B7F4B),
    onSuccess: Color(0xFFFFFFFF),
    warning: Color(0xFF9A5B00),
    onWarning: Color(0xFFFFFFFF),
    info: Color(0xFF2F5FD0),
    onInfo: Color(0xFFFFFFFF),
  );

  static const dark = AppColors(
    success: Color(0xFF6BD99B),
    onSuccess: Color(0xFF00391D),
    warning: Color(0xFFFFB95C),
    onWarning: Color(0xFF4A2800),
    info: Color(0xFFA9C1FF),
    onInfo: Color(0xFF0A2E7A),
  );

  static AppColors of(Brightness b) => b == Brightness.dark ? dark : light;

  @override
  AppColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? warning,
    Color? onWarning,
    Color? info,
    Color? onInfo,
  }) =>
      AppColors(
        success: success ?? this.success,
        onSuccess: onSuccess ?? this.onSuccess,
        warning: warning ?? this.warning,
        onWarning: onWarning ?? this.onWarning,
        info: info ?? this.info,
        onInfo: onInfo ?? this.onInfo,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
    );
  }
}

extension AppThemeContext on BuildContext {
  /// الألوان الدلالية. تعود إلى القيم الفاتحة/الداكنة بحسب السطوع إن لم يُضَف الامتداد (مثل اختبارات بثيم افتراضي).
  AppColors get appColors => Theme.of(this).extension<AppColors>() ?? AppColors.of(Theme.of(this).brightness);
}

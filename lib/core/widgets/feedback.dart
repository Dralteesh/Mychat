import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'app_button.dart';
import 'ui_strings.dart';

/// حوار تأكيد موحّد. يعيد true عند التأكيد، وfalse عند الإلغاء أو الإغلاق.
/// [destructive] يلوّن زر التأكيد بلون الخطر (حذف، مغادرة، مسح).
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String? confirmLabel,
  String? cancelLabel,
  bool destructive = false,
}) async {
  final s = UiStrings.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        AppButton(label: cancelLabel ?? s.cancel, kind: AppButtonKind.text, onPressed: () => Navigator.of(ctx).pop(false)),
        AppButton(
          label: confirmLabel ?? s.confirm,
          kind: destructive ? AppButtonKind.danger : AppButtonKind.primary,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  return result ?? false;
}

enum AppSnackKind { neutral, success, warning, error }

/// إشعار سفلي موحّد بألوان دلالية، مع إجراء اختياري (مثل «تراجع»).
void showAppSnack(
  BuildContext context,
  String message, {
  AppSnackKind kind = AppSnackKind.neutral,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final scheme = Theme.of(context).colorScheme;
  final colors = context.appColors;
  late final Color bg;
  late final Color fg;
  switch (kind) {
    case AppSnackKind.neutral:
      bg = scheme.inverseSurface;
      fg = scheme.onInverseSurface;
    case AppSnackKind.success:
      bg = colors.success;
      fg = colors.onSuccess;
    case AppSnackKind.warning:
      bg = colors.warning;
      fg = colors.onWarning;
    case AppSnackKind.error:
      bg = scheme.error;
      fg = scheme.onError;
  }
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: bg,
      content: Text(message, style: TextStyle(color: fg)),
      action: actionLabel == null ? null : SnackBarAction(label: actionLabel, textColor: fg, onPressed: onAction ?? () {}),
    ));
}

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

enum AppButtonKind { primary, secondary, danger, text }

/// زر موحّد: أنواعه، حالة تحميل (تُعطّل الضغط)، وحجم لمس لا يقل عن 48.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.primary,
    this.icon,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final IconData? icon;
  final bool loading;

  /// يملأ العرض المتاح.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final VoidCallback? cb = loading ? null : onPressed;
    final Widget child = loading
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: Gaps.sm)],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ],
          );

    final Widget button;
    switch (kind) {
      case AppButtonKind.primary:
        button = FilledButton(onPressed: cb, child: child);
      case AppButtonKind.secondary:
        button = OutlinedButton(onPressed: cb, child: child);
      case AppButtonKind.danger:
        button = FilledButton(
          onPressed: cb,
          style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
          child: child,
        );
      case AppButtonKind.text:
        button = TextButton(onPressed: cb, child: child);
    }
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

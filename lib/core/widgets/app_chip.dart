import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

enum AppChipTone { neutral, success, warning, info, error }

/// شريحة موحّدة: للتصفية (قابلة للتحديد) أو للحالة (شارة «مشرف»، «مكتوم»...).
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.icon,
    this.tone = AppChipTone.neutral,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final AppChipTone tone;

  /// للتصفية: يملأ الشريحة بلون التمييز.
  final bool selected;

  /// غير null = قابلة للضغط (يُضمن حجم لمس 48 عبر منطقة الضغط).
  final VoidCallback? onTap;

  (Color bg, Color fg) _colors(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = context.appColors;
    if (selected) return (scheme.secondaryContainer, scheme.onSecondaryContainer);
    switch (tone) {
      case AppChipTone.neutral:
        return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
      case AppChipTone.success:
        return (c.success, c.onSuccess);
      case AppChipTone.warning:
        return (c.warning, c.onWarning);
      case AppChipTone.info:
        return (c.info, c.onInfo);
      case AppChipTone.error:
        return (scheme.error, scheme.onError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _colors(context);
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: fg);
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: Gaps.md, vertical: Gaps.xs + 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Corners.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: Gaps.xs)],
          Flexible(child: Text(label, style: style, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
    if (onTap == null) return chip;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Corners.pill),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.minTouch),
          child: Center(widthFactor: 1, child: chip),
        ),
      ),
    );
  }
}

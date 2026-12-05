import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// عنصر في قائمة خيارات سفلية.
class AppSheetAction<T> {
  const AppSheetAction({required this.value, required this.label, this.icon, this.destructive = false});

  final T value;
  final String label;
  final IconData? icon;

  /// يلوّن العنصر بلون الخطر (حذف، مغادرة).
  final bool destructive;
}

/// BottomSheet موحّد بمقبض وعنوان اختياري ومحتوى يتجنب لوحة المفاتيح والحواف الآمنة.
Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext) builder,
  String? title,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gaps.lg, 0, Gaps.lg, Gaps.sm),
                child: Text(title, style: Theme.of(ctx).textTheme.titleMedium),
              ),
            Flexible(child: builder(ctx)),
          ],
        ),
      ),
    ),
  );
}

/// قائمة خيارات (ضغط مطوّل على رسالة، تثبيت/أرشفة...). تعيد قيمة الخيار أو null عند الإغلاق.
Future<T?> showAppActionSheet<T>(
  BuildContext context, {
  required List<AppSheetAction<T>> actions,
  String? title,
}) {
  return showAppBottomSheet<T>(
    context,
    title: title,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return ListView(
        shrinkWrap: true,
        children: [
          for (final a in actions)
            ListTile(
              minTileHeight: Sizes.minTouch,
              leading: a.icon == null ? null : Icon(a.icon, color: a.destructive ? scheme.error : null),
              title: Text(a.label, style: a.destructive ? TextStyle(color: scheme.error) : null),
              onTap: () => Navigator.of(ctx).pop(a.value),
            ),
        ],
      );
    },
  );
}

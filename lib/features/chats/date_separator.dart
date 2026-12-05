import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_tokens.dart';

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// هل يُعرض فاصل تاريخ فوق رسالة؟ [older] هي الرسالة الأقدم مباشرة (null = أول رسالة).
bool needsDateHeader({required DateTime? older, required DateTime current}) =>
    older == null || !isSameDay(older.toLocal(), current.toLocal());

/// «اليوم» / «أمس» / تاريخ كامل. [now] للاختبار.
String dayLabel(DateTime t, {required String languageCode, DateTime? now}) {
  final n = (now ?? DateTime.now());
  final d = t.toLocal();
  final ar = languageCode == 'ar';
  if (isSameDay(d, n)) return ar ? 'اليوم' : 'Today';
  if (isSameDay(d, n.subtract(const Duration(days: 1)))) return ar ? 'أمس' : 'Yesterday';
  return DateFormat.yMMMMd(languageCode).format(d);
}

/// شريحة التاريخ بين الرسائل.
class DateSeparator extends StatelessWidget {
  const DateSeparator({super.key, required this.date, this.now});

  final DateTime date;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = dayLabel(date, languageCode: Localizations.localeOf(context).languageCode, now: now);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gaps.md),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Gaps.md, vertical: Gaps.xs),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(Corners.pill),
          ),
          child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ),
      ),
    );
  }
}

/// يضع فاصل التاريخ فوق [child] عند الحاجة (للقوائم المعكوسة: الفاصل يظهر فوق أقدم رسائل اليوم).
class WithDateHeader extends StatelessWidget {
  const WithDateHeader({super.key, required this.current, required this.older, required this.child});

  final DateTime current;
  final DateTime? older;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!needsDateHeader(older: older, current: current)) return child;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [DateSeparator(date: current), child],
    );
  }
}

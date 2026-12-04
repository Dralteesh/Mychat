import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/message_status.dart';

/// الوقت إن كانت اليوم، وإلا التاريخ.
String formatChatTime(BuildContext context, DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final locale = Localizations.localeOf(context).toString();
  final sameDay = t.year == n.year && t.month == n.month && t.day == n.day;
  return sameDay ? DateFormat.Hm(locale).format(t) : DateFormat.yMd(locale).format(t);
}

/// أيقونة حالة الرسالة الصادرة.
class StatusTicks extends StatelessWidget {
  const StatusTicks(this.status, {super.key, this.size = 16});

  final MessageStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    switch (status) {
      case MessageStatus.pending:
        return Icon(Icons.schedule, size: size, color: scheme.outline);
      case MessageStatus.sent:
        return Icon(Icons.check, size: size, color: scheme.outline);
      case MessageStatus.delivered:
        return Icon(Icons.done_all, size: size, color: scheme.outline);
      case MessageStatus.read:
        return Icon(Icons.done_all, size: size, color: scheme.primary);
      case MessageStatus.failed:
        return Icon(Icons.error_outline, size: size, color: scheme.error);
    }
  }
}

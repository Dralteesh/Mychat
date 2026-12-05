import 'package:flutter/material.dart';

import '../../domain/call_log.dart';
import '../../domain/entities/message.dart';
import '../../l10n/gen/app_localizations.dart';
import 'call_log_label.dart';
import 'chat_format.dart';

/// سجل مكالمة في وسط المحادثة (رسالة نظام): أيقونة ونص ووقت. الفائتة والمرفوضة بلون الخطأ.
class CallLogTile extends StatelessWidget {
  const CallLogTile({super.key, required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final entry = CallLogEntry.decode(message.body);
    final bad = entry == null || entry.outcome != CallLogOutcome.completed;
    final color = bad ? scheme.error : scheme.onSurfaceVariant;
    final IconData icon = switch (entry) {
      null => Icons.call_end,
      CallLogEntry(outcome: CallLogOutcome.completed, outgoing: true) => Icons.call_made,
      CallLogEntry(outcome: CallLogOutcome.completed) => Icons.call_received,
      CallLogEntry(outcome: CallLogOutcome.missed) => Icons.call_missed,
      _ => Icons.call_end,
    };

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Flexible(child: Text(callLogLabel(l, message.body), style: TextStyle(color: color, fontSize: 13))),
            const SizedBox(width: 8),
            Text(formatChatTime(context, message.createdAt), style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

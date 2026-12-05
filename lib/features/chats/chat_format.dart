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
  const StatusTicks(this.status, {super.key, this.size = 16, this.transport = Transport.internet});

  final MessageStatus status;
  final double size;

  /// الناقل: يظهر رمز صغير بجانب العلامة للقريب/Mesh (الإنترنت هو الأصل فلا رمز له).
  final Transport transport;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = MessageStatusStrings.of(Localizations.localeOf(context).languageCode);
    final icon = switch (status) {
      MessageStatus.pending => Icon(Icons.schedule, size: size, color: scheme.outline),
      MessageStatus.sent => Icon(Icons.check, size: size, color: scheme.outline),
      MessageStatus.delivered => Icon(Icons.done_all, size: size, color: scheme.outline),
      MessageStatus.read => Icon(Icons.done_all, size: size, color: scheme.primary),
      MessageStatus.failed => Icon(Icons.error_outline, size: size, color: scheme.error),
    };
    final via = switch (transport) {
      Transport.internet => null,
      Transport.nearby => Icons.wifi_tethering,
      Transport.mesh => Icons.hub_outlined,
    };
    return Semantics(
      label: s.label(status, transport),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (via != null) ...[Icon(via, size: size - 2, color: scheme.outline), const SizedBox(width: 2)],
            icon,
          ],
        ),
      ),
    );
  }
}

/// نص حالة الرسالة لقارئ الشاشة (لا نعتمد على اللون وحده).
class MessageStatusStrings {
  const MessageStatusStrings._(this.ar);
  factory MessageStatusStrings.of(String languageCode) => MessageStatusStrings._(languageCode == 'ar');
  final bool ar;

  String status(MessageStatus s) => switch (s) {
        MessageStatus.pending => ar ? 'قيد الإرسال' : 'Sending',
        MessageStatus.sent => ar ? 'أُرسلت' : 'Sent',
        MessageStatus.delivered => ar ? 'وصلت' : 'Delivered',
        MessageStatus.read => ar ? 'قُرئت' : 'Read',
        MessageStatus.failed => ar ? 'فشل الإرسال' : 'Failed to send',
      };

  String via(Transport t) => switch (t) {
        Transport.internet => '',
        Transport.nearby => ar ? 'عبر الاتصال القريب' : 'via nearby connection',
        Transport.mesh => ar ? 'عبر شبكة Mesh' : 'via mesh',
      };

  String label(MessageStatus s, Transport t) {
    final v = via(t);
    return v.isEmpty ? status(s) : '${status(s)}، $v';
  }
}

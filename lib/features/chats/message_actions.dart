import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/feedback.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';

enum MessageAction { reply, copy, info }

/// الإجراءات المتاحة لرسالة. رسائل المكالمات لا إجراءات لها، والنسخ لا يظهر بلا نص.
List<MessageAction> availableActions(Message m) {
  if (m.type == MessageType.call) return const [];
  final hasText = (m.body ?? '').trim().isNotEmpty;
  return [MessageAction.reply, if (hasText) MessageAction.copy, MessageAction.info];
}

class _Strs {
  const _Strs(this.ar);
  factory _Strs.of(String code) => _Strs(code == 'ar');
  final bool ar;

  String get reply => ar ? 'رد' : 'Reply';
  String get copy => ar ? 'نسخ' : 'Copy';
  String get info => ar ? 'معلومات الرسالة' : 'Message info';
  String get copied => ar ? 'تم النسخ' : 'Copied';
  String get status => ar ? 'الحالة' : 'Status';
  String get via => ar ? 'عبر' : 'Via';
  String get created => ar ? 'أُنشئت' : 'Created';
  String get sent => ar ? 'أُرسلت' : 'Sent';
  String get delivered => ar ? 'وصلت' : 'Delivered';
  String get read => ar ? 'قُرئت' : 'Read';
  String get hops => ar ? 'عدد القفزات' : 'Hops';

  String statusName(MessageStatus s) => switch (s) {
        MessageStatus.pending => ar ? 'قيد الإرسال' : 'Pending',
        MessageStatus.sent => ar ? 'مرسلة' : 'Sent',
        MessageStatus.delivered => ar ? 'وصلت' : 'Delivered',
        MessageStatus.read => ar ? 'مقروءة' : 'Read',
        MessageStatus.failed => ar ? 'فشل الإرسال' : 'Failed',
      };

  String transportName(Transport t) => switch (t) {
        Transport.internet => ar ? 'الإنترنت' : 'Internet',
        Transport.nearby => ar ? 'اتصال قريب' : 'Nearby',
        Transport.mesh => ar ? 'شبكة Mesh' : 'Mesh',
      };
}

/// صفوف شاشة معلومات الرسالة (تسمية، قيمة). منطق خالص للاختبار.
List<(String label, String value)> messageInfoRows(Message m, {required String languageCode}) {
  final s = _Strs.of(languageCode);
  final fmt = DateFormat.yMd(languageCode).add_Hm();
  String t(DateTime d) => fmt.format(d.toLocal());
  return [
    (s.status, s.statusName(m.status)),
    (s.via, s.transportName(m.transport)),
    (s.created, t(m.createdAt)),
    if (m.sentAt != null) (s.sent, t(m.sentAt!)),
    if (m.deliveredAt != null) (s.delivered, t(m.deliveredAt!)),
    if (m.readAt != null) (s.read, t(m.readAt!)),
    if (m.hopCount > 0) (s.hops, '${m.hopCount}'),
  ];
}

/// قائمة الضغط المطوّل على الرسالة.
Future<void> showMessageActions(
  BuildContext context, {
  required Message message,
  required VoidCallback onReply,
}) async {
  final actions = availableActions(message);
  if (actions.isEmpty) return;
  final lang = Localizations.localeOf(context).languageCode;
  final s = _Strs.of(lang);
  final picked = await showAppActionSheet<MessageAction>(
    context,
    actions: [
      for (final a in actions)
        switch (a) {
          MessageAction.reply => AppSheetAction(value: a, label: s.reply, icon: Icons.reply),
          MessageAction.copy => AppSheetAction(value: a, label: s.copy, icon: Icons.copy_outlined),
          MessageAction.info => AppSheetAction(value: a, label: s.info, icon: Icons.info_outline),
        },
    ],
  );
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case MessageAction.reply:
      onReply();
    case MessageAction.copy:
      await Clipboard.setData(ClipboardData(text: message.body ?? ''));
      if (context.mounted) showAppSnack(context, s.copied, kind: AppSnackKind.success);
    case MessageAction.info:
      await showMessageInfo(context, message);
  }
}

Future<void> showMessageInfo(BuildContext context, Message message) {
  final lang = Localizations.localeOf(context).languageCode;
  final rows = messageInfoRows(message, languageCode: lang);
  return showAppBottomSheet<void>(
    context,
    title: _Strs.of(lang).info,
    builder: (ctx) => ListView(
      shrinkWrap: true,
      children: [
        for (final (label, value) in rows) ListTile(dense: true, title: Text(label), trailing: Text(value)),
      ],
    ),
  );
}

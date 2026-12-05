import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/feedback.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';

enum MessageAction { reply, copy, info, delete }

/// الإجراءات المتاحة لرسالة. رسائل المكالمات لا إجراءات لها، والنسخ لا يظهر بلا نص.
/// الحذف («حذف لدي») يظهر فقط إن وُفّر [canDelete] (الشاشة التي تدعمه).
List<MessageAction> availableActions(Message m, {bool canDelete = false}) {
  if (m.type == MessageType.call) return const [];
  final hasText = (m.body ?? '').trim().isNotEmpty;
  return [MessageAction.reply, if (hasText) MessageAction.copy, MessageAction.info, if (canDelete) MessageAction.delete];
}

class _Strs {
  const _Strs(this.ar);
  factory _Strs.of(String code) => _Strs(code == 'ar');
  final bool ar;

  String get reply => ar ? 'رد' : 'Reply';
  String get copy => ar ? 'نسخ' : 'Copy';
  String get info => ar ? 'معلومات الرسالة' : 'Message info';
  String get copied => ar ? 'تم النسخ' : 'Copied';
  String get delete => ar ? 'حذف لدي' : 'Delete for me';
  String get deleteTitle => ar ? 'حذف الرسالة؟' : 'Delete message?';
  String get deleteBody => ar ? 'ستُحذف من هذا الجهاز فقط ولن تُحذف عند الطرف الآخر.' : 'It will be deleted from this device only, not for the other person.';
  String get deleteConfirm => ar ? 'حذف' : 'Delete';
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
  Future<void> Function()? onDelete,
}) async {
  final actions = availableActions(message, canDelete: onDelete != null);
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
          MessageAction.delete => AppSheetAction(value: a, label: s.delete, icon: Icons.delete_outline, destructive: true),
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
    case MessageAction.delete:
      final ok = await showConfirmDialog(
        context,
        title: s.deleteTitle,
        message: s.deleteBody,
        confirmLabel: s.deleteConfirm,
        destructive: true,
      );
      if (ok) await onDelete?.call();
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

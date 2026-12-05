import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../l10n/gen/app_localizations.dart';
import 'call_log_label.dart';

/// نص مختصر للرسالة في قائمة المحادثات وفي اقتباس الرد.
String messagePreview(AppLocalizations l, Message m) {
  final body = m.body;
  if (body == null) return l.cannotDecrypt;
  if (m.type == MessageType.call) return callLogLabel(l, body);
  final String label;
  switch (m.type) {
    case MessageType.text:
      return body;
    case MessageType.image:
      label = l.photo;
    case MessageType.video:
      label = l.video;
    case MessageType.audio:
      label = l.voiceMessage;
    case MessageType.file:
      final name = m.attachments.isEmpty ? null : m.attachments.first.fileName;
      label = name == null ? l.file : '${l.file}: $name';
    case MessageType.location:
      label = l.location;
    case MessageType.call:
      return callLogLabel(l, body);
  }
  return body.isEmpty ? label : '$label: $body';
}

import '../../domain/call_log.dart';
import '../../domain/entities/call.dart';
import '../../l10n/gen/app_localizations.dart';

/// "1:05" أو "12:30:07" لمدة بالثواني.
String formatCallDuration(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// نص سجل المكالمة (يُستخدم في الفقاعة وفي معاينة قائمة المحادثات).
String callLogLabel(AppLocalizations l, String? body) {
  final e = CallLogEntry.decode(body);
  if (e == null) return l.callFailed;
  final video = e.type == CallType.video;
  switch (e.outcome) {
    case CallLogOutcome.completed:
      final base = e.outgoing
          ? (video ? l.callLogOutgoingVideo : l.callLogOutgoing)
          : (video ? l.callLogIncomingVideo : l.callLogIncoming);
      return '$base · ${formatCallDuration(e.durationSeconds)}';
    case CallLogOutcome.missed:
      return e.outgoing ? l.callLogMissedOutgoing : l.callLogMissed;
    case CallLogOutcome.declined:
      return l.callLogDeclined;
    case CallLogOutcome.failed:
      return l.callLogFailed;
  }
}

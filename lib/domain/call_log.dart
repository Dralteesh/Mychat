import 'package:equatable/equatable.dart';

import 'entities/call.dart';

enum CallLogOutcome { completed, missed, declined, failed }

/// سجل مكالمة يُحفظ محليًا كرسالة نظام (`MessageType.call`) في المحادثة الفردية.
/// كل طرف يسجّل مكالمته بنفسه، فلا شيء منها يُرسل أو يمرّ بالمزامن.
class CallLogEntry extends Equatable {
  const CallLogEntry({
    required this.outgoing,
    required this.type,
    required this.outcome,
    this.durationSeconds = 0,
  });

  final bool outgoing;
  final CallType type;
  final CallLogOutcome outcome;

  /// مدة الحديث الفعلية (للمكتملة فقط).
  final int durationSeconds;

  /// معرّف الرسالة مشتق من المكالمة: تكرار التسجيل لنفس المكالمة يُتجاهل (منع التكرار).
  static String messageId(String callId) => 'call-$callId';

  /// الصيغة المخزّنة في `messages.body`: `v1:out|in:audio|video:<outcome>:<seconds>`.
  String encode() => 'v1:${outgoing ? 'out' : 'in'}:${type.name}:${outcome.name}:$durationSeconds';

  /// يعيد null لأي نص غير صالح (رسالة تالفة لا تُسقط الواجهة).
  static CallLogEntry? decode(String? raw) {
    if (raw == null) return null;
    final p = raw.split(':');
    if (p.length != 5 || p[0] != 'v1') return null;
    if (p[1] != 'out' && p[1] != 'in') return null;
    final type = CallType.values.where((t) => t.name == p[2]).firstOrNull;
    final outcome = CallLogOutcome.values.where((o) => o.name == p[3]).firstOrNull;
    final seconds = int.tryParse(p[4]);
    if (type == null || outcome == null || seconds == null || seconds < 0) return null;
    return CallLogEntry(outgoing: p[1] == 'out', type: type, outcome: outcome, durationSeconds: seconds);
  }

  @override
  List<Object?> get props => [outgoing, type, outcome, durationSeconds];
}

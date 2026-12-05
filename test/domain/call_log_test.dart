import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/call_log.dart';
import 'package:mychat/domain/entities/call.dart';

void main() {
  test('الترميز ثم فك الترميز يعيد القيمة نفسها', () {
    for (final out in [true, false]) {
      for (final t in CallType.values) {
        for (final o in CallLogOutcome.values) {
          final e = CallLogEntry(outgoing: out, type: t, outcome: o, durationSeconds: 83);
          expect(CallLogEntry.decode(e.encode()), e);
        }
      }
    }
  });

  test('الصيغة المخزّنة ثابتة', () {
    const e = CallLogEntry(outgoing: true, type: CallType.audio, outcome: CallLogOutcome.completed, durationSeconds: 5);
    expect(e.encode(), 'v1:out:audio:completed:5');
  });

  test('نص تالف يعيد null ولا يرمي', () {
    for (final bad in [null, '', 'x', 'v2:out:audio:completed:5', 'v1:up:audio:completed:5', 'v1:out:fax:completed:5', 'v1:out:audio:won:5', 'v1:out:audio:completed:x', 'v1:out:audio:completed:-1', 'v1:out:audio:completed:5:6']) {
      expect(CallLogEntry.decode(bad), isNull, reason: '$bad');
    }
  });

  test('معرّف الرسالة مشتق من المكالمة', () {
    expect(CallLogEntry.messageId('c1'), 'call-c1');
  });
}

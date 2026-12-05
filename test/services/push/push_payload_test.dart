import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/push/push_payload.dart';

void main() {
  test('بيانات صالحة', () {
    expect(PushPayload.parse({'type': 'message', 'conversationId': 'alice_bob'}), const PushPayload('alice_bob'));
    expect(PushPayload.parse({'conversationId': 'g-1A2b'}), const PushPayload('g-1A2b'), reason: 'type اختياري');
  });

  test('نوع آخر يُتجاهل', () {
    expect(PushPayload.parse({'type': 'call', 'conversationId': 'a_b'}), isNull);
  });

  test('معرّف مفقود أو بنوع خاطئ', () {
    expect(PushPayload.parse({}), isNull);
    expect(PushPayload.parse({'conversationId': 5}), isNull);
    expect(PushPayload.parse({'conversationId': ''}), isNull);
  });

  test('محارف المسارات مرفوضة (لا حقن في التنقل)', () {
    for (final bad in ['../settings', 'a/b', 'a b', 'a?x=1', 'a#b', '%2e%2e', 'x' * 201]) {
      expect(PushPayload.parse({'conversationId': bad}), isNull, reason: bad);
    }
  });
}

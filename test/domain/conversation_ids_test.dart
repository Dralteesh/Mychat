import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/conversation_ids.dart';

void main() {
  test('المعرّف الفردي لا يعتمد على ترتيب المعاملات', () {
    expect(ConversationIds.direct('b', 'a'), 'a_b');
    expect(ConversationIds.direct('a', 'b'), 'a_b');
  });

  test('محادثة مع النفس مرفوضة', () {
    expect(() => ConversationIds.direct('a', 'a'), throwsArgumentError);
  });

  test('otherMember', () {
    expect(ConversationIds.otherMember(['a', 'b'], 'a'), 'b');
    expect(ConversationIds.otherMember(['a'], 'a'), isNull);
  });
}

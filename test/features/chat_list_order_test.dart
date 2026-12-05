import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/features/chats/chat_list_order.dart';

Conversation c(String id, {DateTime? pinned, bool archived = false}) =>
    Conversation(id: id, kind: ConversationKind.direct, memberIds: const ['a', 'b'], pinnedAt: pinned, isArchived: archived);

void main() {
  final t1 = DateTime(2026, 1, 1);
  final t2 = DateTime(2026, 1, 2);

  group('mainChatList', () {
    test('المثبّتة أولًا (الأحدث تثبيتًا أولًا) ثم البقية بترتيبها', () {
      final out = mainChatList([c('x'), c('p1', pinned: t1), c('y'), c('p2', pinned: t2)]);
      expect(out.map((e) => e.id), ['p2', 'p1', 'x', 'y']);
    });

    test('المؤرشفة لا تظهر في الرئيسية', () {
      final out = mainChatList([c('x'), c('z', archived: true), c('p', pinned: t1, archived: true)]);
      expect(out.map((e) => e.id), ['x']);
    });

    test('قائمة فارغة', () => expect(mainChatList(const []), isEmpty));
  });

  test('archivedChatList تعيد المؤرشفة فقط بترتيبها', () {
    final out = archivedChatList([c('x'), c('a1', archived: true), c('a2', archived: true)]);
    expect(out.map((e) => e.id), ['a1', 'a2']);
  });

  group('canPinAnother', () {
    test('حتى $maxPinnedChats مثبّتة', () {
      expect(canPinAnother([c('1', pinned: t1), c('2', pinned: t1)]), isTrue);
      expect(canPinAnother([c('1', pinned: t1), c('2', pinned: t1), c('3', pinned: t1)]), isFalse);
    });

    test('المؤرشفة لا تُحتسب', () {
      expect(canPinAnother([c('1', pinned: t1), c('2', pinned: t1), c('3', pinned: t1, archived: true)]), isTrue);
    });
  });

  test('نصوص عربية وإنجليزية غير فارغة ومختلفة', () {
    final ar = ChatOrganizeStrings.of('ar');
    final en = ChatOrganizeStrings.of('en');
    expect(ar.pin, isNot(en.pin));
    expect(ar.archivedCount(2), contains('2'));
    expect(en.pinLimit, contains('$maxPinnedChats'));
  });
}

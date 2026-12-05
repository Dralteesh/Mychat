import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/group_rules.dart';
import 'package:mychat/services/groups/group_service.dart';

import '../../helpers/fakes.dart';

Matcher fails(GroupErrorCode c) => throwsA(isA<GroupRuleException>().having((e) => e.code, 'code', c));

void main() {
  late FakeChatLocalStore store;
  late FakeGroupGateway gateway;
  late GroupService svc;

  GroupService svcFor(String uid) => GroupService(myUid: uid, store: store, gateway: gateway, newId: () => 'g1');

  setUp(() {
    store = FakeChatLocalStore();
    gateway = FakeGroupGateway();
    svc = svcFor('a');
  });

  Future<String> create() => svc.createGroup(title: ' أصدقاء ', memberIds: ['b', 'c']);

  test('الإنشاء يكتب في السحابة ثم محليًا', () async {
    final id = await create();
    expect(id, 'g1');
    expect(gateway.calls, ['create:g1:a']);
    final c = (await store.getConversation('g1'))!;
    expect(c.kind, ConversationKind.group);
    expect(c.title, 'أصدقاء');
    expect(c.memberIds, ['a', 'b', 'c']);
    expect(c.adminIds, ['a']);
  });

  test('مخالفة القواعد لا تلمس السحابة ولا المحلي', () async {
    await expectLater(svc.createGroup(title: 'x', memberIds: ['b']), fails(GroupErrorCode.tooFewMembers));
    expect(gateway.calls, isEmpty);
    expect(await store.getConversation('g1'), isNull);
  });

  test('فشل السحابة عند الإنشاء لا يترك مجموعة محلية', () async {
    gateway.error = Exception('offline');
    await expectLater(create(), throwsException);
    expect(await store.getConversation('g1'), isNull);
  });

  test('إضافة عضو تحدّث السحابة والمحلي', () async {
    await create();
    await svc.addMembers('g1', ['d']);
    expect(gateway.states['g1']!.memberIds, ['a', 'b', 'c', 'd']);
    expect((await store.getConversation('g1'))!.memberIds, ['a', 'b', 'c', 'd']);
  });

  test('فشل السحابة عند التعديل يُبقي المحلي كما هو', () async {
    await create();
    gateway.error = Exception('offline');
    await expectLater(svc.rename('g1', 'جديد'), throwsException);
    expect((await store.getConversation('g1'))!.title, 'أصدقاء');
  });

  test('غير المشرف لا يعدّل', () async {
    await create();
    await expectLater(svcFor('b').addMembers('g1', ['d']), fails(GroupErrorCode.notAdmin));
    expect(gateway.calls, ['create:g1:a']);
  });

  test('ترقية وخفض وإزالة وإعادة تسمية', () async {
    await create();
    await svc.promote('g1', 'b');
    expect((await store.getConversation('g1'))!.adminIds, ['a', 'b']);
    await svc.demote('g1', 'b');
    await svc.removeMember('g1', 'c');
    await svc.rename('g1', 'فريق');
    final c = (await store.getConversation('g1'))!;
    expect(c.adminIds, ['a']);
    expect(c.memberIds, ['a', 'b']);
    expect(c.title, 'فريق');
  });

  test('مجموعة غير موجودة أو فردية', () async {
    await expectLater(svc.rename('nope', 'x'), fails(GroupErrorCode.notFound));
    await store.upsertConversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);
    await expectLater(svc.rename('a_b', 'x'), fails(GroupErrorCode.notFound));
  });

  test('المغادرة تحذف محليًا وتُرقّي مشرفًا بديلًا في السحابة', () async {
    await create();
    await svc.leave('g1');
    expect(await store.getConversation('g1'), isNull);
    expect(gateway.states['g1']!.memberIds, ['b', 'c']);
    expect(gateway.states['g1']!.adminIds, ['b']);
  });

  test('آخر عضو يغادر فتُحذف المجموعة من السحابة', () async {
    await store.upsertConversation(
        id: 'solo', kind: ConversationKind.group, memberIds: ['a'], adminIds: ['a'], title: 't');
    gateway.states['solo'] = const GroupState(title: 't', memberIds: ['a'], adminIds: ['a']);
    await svc.leave('solo');
    expect(gateway.calls, ['delete:solo']);
    expect(await store.getConversation('solo'), isNull);
  });

  test('فشل السحابة عند المغادرة يُبقي المجموعة محليًا', () async {
    await create();
    gateway.error = Exception('offline');
    await expectLater(svc.leave('g1'), throwsException);
    expect(await store.getConversation('g1'), isNotNull);
  });
}

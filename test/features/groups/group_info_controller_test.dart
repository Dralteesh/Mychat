import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/features/groups/group_info_controller.dart';
import 'package:mychat/features/groups/group_ui_error.dart';
import 'package:mychat/features/groups/member_lookup.dart';
import 'package:mychat/services/groups/group_service.dart';

import '../../helpers/fakes.dart';

AppUser u(String uid, String phone) => AppUser(uid: uid, displayName: uid, phone: phone, publicKey: 'pk$uid');

void main() {
  late FakeChatLocalStore store;
  late FakeUserDirectory dir;
  late FakeGroupGateway gateway;

  GroupService svcFor(String uid) => GroupService(myUid: uid, store: store, gateway: gateway, newId: () => 'g1');

  GroupInfoController ctrlFor(String uid) => GroupInfoController(
        groupId: 'g1',
        groups: svcFor(uid),
        lookup: MemberLookup(directory: dir, myUid: uid, cacheUser: store.upsertUser),
      );

  setUp(() async {
    store = FakeChatLocalStore();
    gateway = FakeGroupGateway();
    dir = FakeUserDirectory()
      ..byUid['d'] = u('d', '+966504444444')
      ..byUid['b'] = u('b', '+966501111111');
    // المجموعة g1: أنا (a) مشرف، وأعضاء b وc
    await svcFor('a').createGroup(title: 'أصدقاء', memberIds: ['b', 'c']);
    gateway.calls.clear();
  });

  Future<List<String>> members() async => (await store.getConversation('g1'))!.memberIds;
  Future<List<String>> admins() async => (await store.getConversation('g1'))!.adminIds;

  test('إضافة عضو برقمه: يُحدَّث السحابة والمحلي', () async {
    final c = ctrlFor('a');
    expect(await c.addByPhone('+966504444444', currentMembers: (await members()).toSet()), isTrue);
    expect(await members(), ['a', 'b', 'c', 'd']);
    expect(gateway.calls, ['update:g1']);
    expect(store.users['d'], isNotNull);
  });

  test('إضافة عضو موجود: alreadyAdded دون طلب سحابة', () async {
    final c = ctrlFor('a');
    expect(await c.addByPhone('+966501111111', currentMembers: (await members()).toSet()), isFalse);
    expect(c.state.error, GroupUiError.alreadyAdded);
    expect(gateway.calls, isEmpty);
  });

  test('رقم غير مسجّل', () async {
    final c = ctrlFor('a');
    expect(await c.addByPhone('+966508888888', currentMembers: const {}), isFalse);
    expect(c.state.error, GroupUiError.userNotFound);
  });

  test('غير المشرف لا يستطيع الإضافة ولا الإزالة', () async {
    final c = ctrlFor('b');
    expect(await c.remove('c'), isFalse);
    expect(c.state.error, GroupUiError.notAdmin);
    expect(await c.addByPhone('+966504444444', currentMembers: const {}), isFalse);
    expect(c.state.error, GroupUiError.notAdmin);
    expect(gateway.calls, isEmpty);
  });

  test('إزالة عضو', () async {
    final c = ctrlFor('a');
    expect(await c.remove('c'), isTrue);
    expect(await members(), ['a', 'b']);
  });

  test('ترقية ثم خفض', () async {
    final c = ctrlFor('a');
    expect(await c.promote('b'), isTrue);
    expect(await admins(), ['a', 'b']);
    expect(await c.demote('b'), isTrue);
    expect(await admins(), ['a']);
  });

  test('إعادة تسمية: صالحة وغير صالحة', () async {
    final c = ctrlFor('a');
    expect(await c.rename('  اسم   جديد '), isTrue);
    expect((await store.getConversation('g1'))!.title, 'اسم جديد');
    expect(await c.rename('   '), isFalse);
    expect(c.state.error, GroupUiError.invalidTitle);
  });

  test('المغادرة تحذف المحادثة محليًا', () async {
    final c = ctrlFor('b');
    expect(await c.leave(), isTrue);
    expect(await store.getConversation('g1'), isNull);
  });

  test('فشل الشبكة لا يغيّر المحلي ويعرض network', () async {
    final c = ctrlFor('a');
    gateway.error = Exception('offline');
    expect(await c.rename('جديد'), isFalse);
    expect(c.state.error, GroupUiError.network);
    expect((await store.getConversation('g1'))!.title, 'أصدقاء');
  });

  test('رفض الخادم: denied', () async {
    final c = ctrlFor('a');
    gateway.error = const PermanentSendFailure('permission-denied');
    expect(await c.remove('c'), isFalse);
    expect(c.state.error, GroupUiError.denied);
  });

  test('بلا خدمات: unavailable', () async {
    final c = GroupInfoController(groupId: 'g1', groups: null, lookup: null);
    expect(await c.rename('x'), isFalse);
    expect(c.state.error, GroupUiError.unavailable);
    expect(await c.addByPhone('+966501111111', currentMembers: const {}), isFalse);
  });

  test('النجاح يمسح الخطأ السابق', () async {
    final c = ctrlFor('a');
    await c.rename('   ');
    expect(c.state.error, isNotNull);
    await c.rename('صحيح');
    expect(c.state.error, isNull);
  });
}

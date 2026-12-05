import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/features/groups/group_ui_error.dart';
import 'package:mychat/features/groups/member_lookup.dart';
import 'package:mychat/features/groups/new_group_controller.dart';
import 'package:mychat/services/groups/group_service.dart';

import '../../helpers/fakes.dart';

AppUser u(String uid, String phone, {String key = 'pk'}) =>
    AppUser(uid: uid, displayName: 'اسم $uid', phone: phone, publicKey: key);

void main() {
  late FakeChatLocalStore store;
  late FakeUserDirectory dir;
  late FakeGroupGateway gateway;
  late NewGroupController c;

  setUp(() {
    store = FakeChatLocalStore();
    gateway = FakeGroupGateway();
    dir = FakeUserDirectory()
      ..byUid['b'] = u('b', '+966501111111')
      ..byUid['c'] = u('c', '+966502222222')
      ..byUid['me'] = u('me', '+966509999999')
      ..byUid['nokey'] = u('nokey', '+966503333333', key: '');
    c = NewGroupController(
      lookup: MemberLookup(directory: dir, myUid: 'me', cacheUser: store.upsertUser),
      groups: GroupService(myUid: 'me', store: store, gateway: gateway, newId: () => 'g1'),
    );
  });

  group('إضافة الأعضاء', () {
    test('رقم غير صالح', () async {
      await c.addByPhone('0501');
      expect(c.state.error, GroupUiError.invalidPhone);
    });

    test('غير مسجّل أو بلا مفتاح', () async {
      await c.addByPhone('+966508888888');
      expect(c.state.error, GroupUiError.userNotFound);
      await c.addByPhone('+966503333333');
      expect(c.state.error, GroupUiError.userNotFound);
    });

    test('رقمي أنا', () async {
      await c.addByPhone('+966509999999');
      expect(c.state.error, GroupUiError.self);
    });

    test('فشل الشبكة', () async {
      dir.offline = true;
      await c.addByPhone('+966501111111');
      expect(c.state.error, GroupUiError.network);
      expect(c.state.busy, isFalse);
    });

    test('نجاح: يُضاف ويُخزَّن محليًا ويُمسح الخطأ السابق', () async {
      await c.addByPhone('bad');
      await c.addByPhone('+966 50 111 1111');
      expect(c.state.members.map((m) => m.uid), ['b']);
      expect(c.state.error, isNull);
      expect(store.users['b'], isNotNull);
    });

    test('المكرر يُرفض', () async {
      await c.addByPhone('+966501111111');
      await c.addByPhone('+966501111111');
      expect(c.state.error, GroupUiError.alreadyAdded);
      expect(c.state.members.length, 1);
    });

    test('remove', () async {
      await c.addByPhone('+966501111111');
      await c.addByPhone('+966502222222');
      c.remove('b');
      expect(c.state.members.map((m) => m.uid), ['c']);
    });
  });

  group('الإنشاء', () {
    test('أعضاء قليلون (أنا + واحد)', () async {
      await c.addByPhone('+966501111111');
      expect(await c.create('أصدقاء'), isNull);
      expect(c.state.error, GroupUiError.tooFewMembers);
      expect(gateway.calls, isEmpty);
    });

    test('عنوان غير صالح', () async {
      await c.addByPhone('+966501111111');
      await c.addByPhone('+966502222222');
      expect(await c.create('   '), isNull);
      expect(c.state.error, GroupUiError.invalidTitle);
    });

    test('نجاح: يعيد المعرّف وتُنشأ في السحابة ومحليًا', () async {
      await c.addByPhone('+966501111111');
      await c.addByPhone('+966502222222');
      expect(await c.create(' أصدقاء '), 'g1');
      expect(gateway.calls, ['create:g1:me']);
      final conv = (await store.getConversation('g1'))!;
      expect(conv.kind, ConversationKind.group);
      expect(conv.memberIds, ['me', 'b', 'c']);
      expect(c.state.busy, isFalse);
      expect(c.state.error, isNull);
    });

    test('فشل الشبكة يُبقي الأعضاء ولا يُنشئ محليًا', () async {
      await c.addByPhone('+966501111111');
      await c.addByPhone('+966502222222');
      gateway.error = Exception('offline');
      expect(await c.create('أصدقاء'), isNull);
      expect(c.state.error, GroupUiError.network);
      expect(c.state.members.length, 2);
      expect(await store.getConversation('g1'), isNull);
    });

    test('رفض القواعد على الخادم', () async {
      await c.addByPhone('+966501111111');
      await c.addByPhone('+966502222222');
      gateway.error = const PermanentSendFailure('permission-denied');
      expect(await c.create('أصدقاء'), isNull);
      expect(c.state.error, GroupUiError.denied);
    });
  });

  test('بلا خدمات (وضع محلي): unavailable', () async {
    final local = NewGroupController(lookup: null, groups: null);
    await local.addByPhone('+966501111111');
    expect(local.state.error, GroupUiError.unavailable);
    expect(await local.create('x'), isNull);
  });
}

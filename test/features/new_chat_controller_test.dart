import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/features/chats/new_chat_controller.dart';
import 'package:mychat/services/sync/chat_service.dart';
import 'package:mychat/services/sync/peer_resolver.dart';
import 'package:mychat/services/sync/sync_engine.dart';

import '../helpers/fakes.dart';

void main() {
  late FakeChatLocalStore store;
  late FakeUserDirectory dir;
  late SyncEngine engine;
  late NewChatController c;

  setUp(() {
    store = FakeChatLocalStore();
    dir = FakeUserDirectory()
      ..byUid['bob'] = const AppUser(uid: 'bob', displayName: 'بوب', phone: '+966501111111', publicKey: 'pkB')
      ..byUid['me'] = const AppUser(uid: 'me', displayName: 'أنا', phone: '+966502222222', publicKey: 'pkMe')
      ..byUid['nokey'] = const AppUser(uid: 'nokey', displayName: 'ن', phone: '+966503333333', publicKey: '');
    engine = SyncEngine(
      myUid: 'me',
      store: store,
      remote: FakeRemote(),
      peers: PeerResolver(store, dir),
      cipher: FakeCipher('pkMe'),
    );
    c = NewChatController(directory: dir, chats: ChatService(myUid: 'me', store: store, engine: engine), myUid: 'me');
  });

  tearDown(() => engine.dispose());

  test('رقم غير صالح', () async {
    expect(await c.start('0501'), isNull);
    expect(c.state.error, NewChatError.invalidPhone);
  });

  test('رقم غير مسجّل أو بلا مفتاح', () async {
    expect(await c.start('+966509999999'), isNull);
    expect(c.state.error, NewChatError.notFound);
    expect(await c.start('+966503333333'), isNull);
    expect(c.state.error, NewChatError.notFound);
  });

  test('رقمي أنا', () async {
    expect(await c.start('+966502222222'), isNull);
    expect(c.state.error, NewChatError.self);
  });

  test('فشل الشبكة', () async {
    dir.offline = true;
    expect(await c.start('+966501111111'), isNull);
    expect(c.state.error, NewChatError.network);
  });

  test('نجاح: يعيد معرّف المحادثة ويخزّن المستخدم', () async {
    final id = await c.start('+966 50 111 1111');
    expect(id, 'bob_me');
    expect(store.users['bob'], isNotNull);
    expect(c.state.error, isNull);
  });

  test('بلا مزامن (وضع محلي): unavailable', () async {
    final local = NewChatController(directory: null, chats: null, myUid: null);
    expect(await local.start('+966501111111'), isNull);
    expect(local.state.error, NewChatError.unavailable);
  });
}

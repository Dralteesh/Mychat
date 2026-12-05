import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/database.dart';
import 'package:mychat/data/local/drift_chat_local_store.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';

/// يتطلب sqlite3 ومولّد Drift كما في CI.
void main() {
  late AppDatabase db;
  late DriftChatLocalStore store;

  Message msg(String id, DateTime at, {String conv = 'a_b'}) =>
      Message(id: id, conversationId: conv, senderId: 'b', type: MessageType.text, createdAt: at, body: 'نص $id');

  final t1 = DateTime(2026, 1, 1, 10, 1);
  final t2 = DateTime(2026, 1, 1, 10, 2);
  final t3 = DateTime(2026, 1, 1, 10, 3);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftChatLocalStore(db);
    await store.upsertConversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);
  });

  tearDown(() => db.close());

  group('deleteMessage', () {
    test('يحذف الرسالة ويحدّث آخر رسالة إلى السابقة', () async {
      await store.insertMessageIfAbsent(msg('m1', t1), incoming: true);
      await store.insertMessageIfAbsent(msg('m2', t2), incoming: true);
      await store.deleteMessage('m2');
      expect(await store.getMessage('m2'), isNull);
      expect((await store.getConversation('a_b'))!.lastMessage!.id, 'm1');
    });

    test('حذف الوحيدة يترك المحادثة بلا آخر رسالة', () async {
      await store.insertMessageIfAbsent(msg('m1', t1), incoming: true);
      await store.deleteMessage('m1');
      expect((await store.getConversation('a_b'))!.lastMessage, isNull);
    });

    test('لا تعود الرسالة المحذوفة عند إعادة المزامنة', () async {
      await store.insertMessageIfAbsent(msg('m1', t1), incoming: true);
      await store.deleteMessage('m1');
      expect(await store.insertMessageIfAbsent(msg('m1', t1), incoming: true), isFalse);
      expect(await store.getMessage('m1'), isNull);
    });

    test('معرّف غير موجود لا يرمي ويمنع إدراجه لاحقًا', () async {
      await store.deleteMessage('ghost');
      expect(await store.insertMessageIfAbsent(msg('ghost', t1), incoming: true), isFalse);
    });

    test('حذف رسالة لا يمس غيرها', () async {
      await store.insertMessageIfAbsent(msg('m1', t1), incoming: true);
      await store.insertMessageIfAbsent(msg('m2', t2), incoming: true);
      await store.deleteMessage('m1');
      expect(await store.getMessage('m2'), isNotNull);
    });
  });

  group('deleteConversation + المزامنة', () {
    test('الرسائل القديمة لا تعود، والأحدث بعد الحذف تُدرج', () async {
      await store.insertMessageIfAbsent(msg('m1', DateTime(2020, 1, 1)), incoming: true);
      await store.deleteConversation('a_b');
      await store.upsertConversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);

      expect(await store.insertMessageIfAbsent(msg('m1', DateTime(2020, 1, 1)), incoming: true), isFalse);
      expect(await store.insertMessageIfAbsent(msg('old', DateTime(2020, 6, 1)), incoming: true), isFalse);
      expect(await store.insertMessageIfAbsent(msg('new', DateTime.now().add(const Duration(minutes: 1))), incoming: true), isTrue);
    });

    test('الحذف لا يؤثر على محادثة أخرى', () async {
      await store.upsertConversation(id: 'a_c', kind: ConversationKind.direct, memberIds: ['a', 'c']);
      await store.deleteConversation('a_b');
      expect(await store.insertMessageIfAbsent(msg('x', t3, conv: 'a_c'), incoming: true), isTrue);
    });
  });
}

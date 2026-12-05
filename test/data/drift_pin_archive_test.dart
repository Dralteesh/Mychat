import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/database.dart';
import 'package:mychat/data/local/drift_chat_local_store.dart';
import 'package:mychat/domain/entities/conversation.dart';

/// يتطلب sqlite3 ومولّد Drift كما في CI.
void main() {
  late AppDatabase db;
  late DriftChatLocalStore store;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftChatLocalStore(db);
    await store.upsertConversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);
  });

  tearDown(() => db.close());

  test('الافتراضي: غير مثبّتة وغير مؤرشفة', () async {
    final c = (await store.getConversation('a_b'))!;
    expect(c.isPinned, isFalse);
    expect(c.pinnedAt, isNull);
    expect(c.isArchived, isFalse);
  });

  test('setPinned يثبّت بالوقت المعطى ويلغي التثبيت', () async {
    final at = DateTime(2026, 3, 4, 5, 6);
    await store.setPinned('a_b', true, at: at);
    var c = (await store.getConversation('a_b'))!;
    expect(c.isPinned, isTrue);
    expect(c.pinnedAt, at);

    await store.setPinned('a_b', false);
    c = (await store.getConversation('a_b'))!;
    expect(c.isPinned, isFalse);
  });

  test('setArchived يؤرشف ويلغي الأرشفة دون مساس بالكتم والتثبيت', () async {
    await store.setMuted('a_b', true);
    await store.setPinned('a_b', true);
    await store.setArchived('a_b', true);
    var c = (await store.getConversation('a_b'))!;
    expect(c.isArchived, isTrue);
    expect(c.isMuted, isTrue);
    expect(c.isPinned, isTrue);

    await store.setArchived('a_b', false);
    c = (await store.getConversation('a_b'))!;
    expect(c.isArchived, isFalse);
  });

  test('معرّف مجهول لا يرمي', () async {
    await store.setPinned('nope', true);
    await store.setArchived('nope', true);
    expect(await store.getConversation('nope'), isNull);
  });
}

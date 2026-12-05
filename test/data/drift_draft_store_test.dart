import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/database.dart';
import 'package:mychat/data/local/drift_chat_local_store.dart';
import 'package:mychat/data/local/drift_draft_store.dart';
import 'package:mychat/domain/entities/conversation.dart';

/// يتطلب sqlite3 على المضيف ومولّد Drift (build_runner) كما في CI.
void main() {
  late AppDatabase db;
  late DriftDraftStore drafts;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    drafts = DriftDraftStore(db);
    final chats = DriftChatLocalStore(db);
    await chats.upsertConversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);
  });

  tearDown(() => db.close());

  test('حفظ ثم تحميل', () async {
    expect(await drafts.load('a_b'), isNull);
    await drafts.save('a_b', 'مسودة');
    expect(await drafts.load('a_b'), 'مسودة');
  });

  test('الحفظ مرة ثانية يستبدل', () async {
    await drafts.save('a_b', 'أول');
    await drafts.save('a_b', 'ثاني');
    expect(await drafts.load('a_b'), 'ثاني');
  });

  test('النص الفارغ يحذف المسودة', () async {
    await drafts.save('a_b', 'نص');
    await drafts.save('a_b', '  ');
    expect(await drafts.load('a_b'), isNull);
  });

  test('حذف المحادثة يحذف مسودتها', () async {
    await drafts.save('a_b', 'نص');
    await DriftChatLocalStore(db).deleteConversation('a_b');
    expect(await drafts.load('a_b'), isNull);
  });

  test('watchAll يعيد المسودات غير الفارغة ويتحدّث', () async {
    final chats = DriftChatLocalStore(db);
    await chats.upsertConversation(id: 'a_c', kind: ConversationKind.direct, memberIds: ['a', 'c']);
    await drafts.save('a_b', 'نص ١');
    await drafts.save('a_c', 'نص ٢');
    expect(await drafts.watchAll().first, {'a_b': 'نص ١', 'a_c': 'نص ٢'});
    await drafts.save('a_b', '');
    expect(await drafts.watchAll().first, {'a_c': 'نص ٢'});
  });
}

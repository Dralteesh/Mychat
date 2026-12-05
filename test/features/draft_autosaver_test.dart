import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/repositories/draft_store.dart';
import 'package:mychat/features/chats/draft_autosaver.dart';

class FakeDraftStore implements DraftStore {
  final data = <String, String>{};
  final writes = <(String, String)>[];
  bool failSave = false;
  bool failLoad = false;

  @override
  Future<String?> load(String id) async {
    if (failLoad) throw StateError('load');
    return data[id];
  }

  @override
  Future<void> save(String id, String text) async {
    if (failSave) throw StateError('save');
    writes.add((id, text));
    if (text.trim().isEmpty) {
      data.remove(id);
    } else {
      data[id] = text;
    }
  }

  @override
  Stream<Map<String, String>> watchAll() => Stream.value(Map.of(data));
}

void main() {
  const delay = Duration(milliseconds: 30);
  late FakeDraftStore store;
  late DraftAutosaver saver;

  setUp(() {
    store = FakeDraftStore();
    saver = DraftAutosaver(store: store, conversationId: 'c1', delay: delay);
  });

  test('الكتابة السريعة تُدمج في حفظ واحد بآخر نص', () async {
    saver.onChanged('م');
    saver.onChanged('مر');
    saver.onChanged('مرحبا');
    expect(store.writes, isEmpty);
    await Future<void>.delayed(delay * 3);
    expect(store.writes, [('c1', 'مرحبا')]);
  });

  test('flush يكتب فورًا ثم لا يكرر', () async {
    saver.onChanged('نص');
    await saver.flush();
    expect(store.data['c1'], 'نص');
    await saver.flush();
    await Future<void>.delayed(delay * 3);
    expect(store.writes.length, 1);
  });

  test('flush بلا تغييرات لا يكتب شيئًا', () async {
    await saver.flush();
    expect(store.writes, isEmpty);
  });

  test('clear يحذف المسودة ويُلغي الحفظ المعلّق', () async {
    store.data['c1'] = 'قديم';
    saver.onChanged('جديد');
    await saver.clear();
    await Future<void>.delayed(delay * 3);
    expect(store.data.containsKey('c1'), isFalse);
    expect(store.writes.where((w) => w.$2 == 'جديد'), isEmpty);
  });

  test('تفريغ الحقل يحذف المسودة', () async {
    store.data['c1'] = 'نص';
    saver.onChanged('   ');
    await saver.flush();
    expect(store.data.containsKey('c1'), isFalse);
  });

  test('restore يعيد المسودة المحفوظة أو null', () async {
    expect(await saver.restore(), isNull);
    store.data['c1'] = 'محفوظ';
    expect(await saver.restore(), 'محفوظ');
  });

  test('الأخطاء لا ترمي', () async {
    store.failSave = true;
    store.failLoad = true;
    saver.onChanged('x');
    await saver.flush();
    await saver.clear();
    expect(await saver.restore(), isNull);
  });

  test('المسودات معزولة لكل محادثة', () async {
    final other = DraftAutosaver(store: store, conversationId: 'c2', delay: delay);
    saver.onChanged('أ');
    other.onChanged('ب');
    await saver.flush();
    await other.flush();
    expect(store.data, {'c1': 'أ', 'c2': 'ب'});
  });
}

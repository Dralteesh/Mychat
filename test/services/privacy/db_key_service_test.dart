import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/crypto/key_value_store.dart';
import 'package:mychat/services/privacy/db_key_service.dart';

class MemoryStore implements KeyValueStore {
  final map = <String, String>{};
  bool failReads = false;
  int writes = 0;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('keystore down');
    return map[key];
  }

  @override
  Future<void> write(String key, String value) async {
    writes++;
    map[key] = value;
  }

  @override
  Future<void> delete(String key) async => map.remove(key);
}

void main() {
  test('يولّد مفتاح hex من 64 خانة ويحفظه', () async {
    final store = MemoryStore();
    final key = await DbKeyService(store, random: Random(1)).ensureKey();
    expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(store.map[DbKeyService.storageKey], key);
  });

  test('يعيد المفتاح نفسه ولا يولّد ثانية', () async {
    final store = MemoryStore();
    final s = DbKeyService(store);
    final a = await s.ensureKey();
    final b = await DbKeyService(store).ensureKey();
    expect(b, a);
    expect(store.writes, 1);
  });

  test('استدعاءان متزامنان يولّدان مفتاحًا واحدًا', () async {
    final store = MemoryStore();
    final s = DbKeyService(store);
    final keys = await Future.wait([s.ensureKey(), s.ensureKey()]);
    expect(keys[0], keys[1]);
    expect(store.writes, 1);
  });

  test('فشل القراءة يرمي DbKeyUnavailable ولا يستبدل المفتاح', () async {
    final store = MemoryStore()..map[DbKeyService.storageKey] = 'a' * 64;
    store.failReads = true;
    await expectLater(DbKeyService(store).ensureKey(), throwsA(isA<DbKeyUnavailable>()));
    expect(store.writes, 0);
    expect(store.map[DbKeyService.storageKey], 'a' * 64);
  });

  test('قيمة تالفة تُستبدل بمفتاح صالح', () async {
    final store = MemoryStore()..map[DbKeyService.storageKey] = 'xyz';
    final key = await DbKeyService(store).ensureKey();
    expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('hasKey وdeleteKey', () async {
    final store = MemoryStore();
    final s = DbKeyService(store);
    expect(await s.hasKey(), isFalse);
    await s.ensureKey();
    expect(await s.hasKey(), isTrue);
    await s.deleteKey();
    expect(await s.hasKey(), isFalse);
  });
}

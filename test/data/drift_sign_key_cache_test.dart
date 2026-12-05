import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/database.dart';
import 'package:mychat/data/local/drift_sign_key_cache.dart';

void main() {
  late AppDatabase db;
  late DriftSignKeyCache cache;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cache = DriftSignKeyCache(db, now: () => DateTime.fromMillisecondsSinceEpoch(1000));
  });
  tearDown(() => db.close());

  test('غير موجود يعيد null', () async {
    expect(await cache.read('bob'), isNull);
  });

  test('كتابة ثم قراءة', () async {
    final key = Uint8List.fromList(List.filled(32, 4));
    await cache.write('bob', key);
    expect(await cache.read('bob'), key);
  });

  test('الكتابة الثانية تستبدل المفتاح', () async {
    await cache.write('bob', Uint8List.fromList(List.filled(32, 1)));
    await cache.write('bob', Uint8List.fromList(List.filled(32, 2)));
    expect(await cache.read('bob'), List.filled(32, 2));
    expect((await db.select(db.peerSignKeysTable).get()).length, 1);
  });

  test('قيمة مخزّنة بترميز تالف تعيد null', () async {
    await db.into(db.peerSignKeysTable).insert(
          PeerSignKeysTableCompanion.insert(uid: 'bob', signKey: '%%%', updatedAt: 1),
        );
    expect(await cache.read('bob'), isNull);
  });
}

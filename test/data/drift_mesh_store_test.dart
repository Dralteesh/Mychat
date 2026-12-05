import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/database.dart';
import 'package:mychat/data/local/drift_mesh_store.dart';
import 'package:mychat/services/mesh/mesh_envelope.dart';
import 'package:mychat/services/mesh/mesh_store.dart';

final _t0 = DateTime.fromMillisecondsSinceEpoch(1760000000000);

MeshEnvelope _msg(String id, {String to = 'bob'}) => MeshEnvelope.message(
      id: id,
      from: 'alice',
      to: to,
      at: _t0,
      nonce: 'n',
      ciphertext: 'c-$id',
    ).withSig('sig-$id');

QueuedEnvelope _q(MeshEnvelope e, int minute, {int ttlMinutes = 60}) => QueuedEnvelope(
      envelope: e,
      receivedAt: _t0.add(Duration(minutes: minute)),
      expiresAt: _t0.add(Duration(minutes: minute + ttlMinutes)),
    );

/// عقد مشترك: التنفيذ في الذاكرة والتنفيذ على Drift يجب أن يتصرفا بنفس الشكل.
void meshStoreContract(Future<MeshStore> Function() make) {
  late MeshStore store;
  setUp(() async => store = await make());

  test('markSeen: جديد true ثم مكرر false', () async {
    expect(await store.markSeen('msg:a', _t0), isTrue);
    expect(await store.markSeen('msg:a', _t0), isFalse);
    expect(await store.markSeen('ack:a', _t0), isTrue);
  });

  test('pending مرتّب من الأقدم استلامًا ويحفظ حقول الظرف', () async {
    await store.enqueue(_q(_msg('m2'), 2), maxSize: 10);
    await store.enqueue(_q(_msg('m1').forwarded(), 1), maxSize: 10);
    final list = await store.pending(_t0.add(const Duration(minutes: 5)));
    expect(list.map((q) => q.envelope.id), ['m1', 'm2']);
    final first = list.first.envelope;
    expect(first.hop, 1);
    expect(first.ttl, 4);
    expect(first.sig, 'sig-m1');
    expect(first.ciphertext, 'c-m1');
    expect(list.first.expiresAt, _t0.add(const Duration(minutes: 61)));
  });

  test('pending يستثني المنتهي الصلاحية', () async {
    await store.enqueue(_q(_msg('old'), 0, ttlMinutes: 10), maxSize: 10);
    await store.enqueue(_q(_msg('new'), 0, ttlMinutes: 100), maxSize: 10);
    final list = await store.pending(_t0.add(const Duration(minutes: 20)));
    expect(list.map((q) => q.envelope.id), ['new']);
  });

  test('نفس الظرف يُستبدل ولا يتكرر', () async {
    await store.enqueue(_q(_msg('m1'), 1, ttlMinutes: 10), maxSize: 10);
    await store.enqueue(_q(_msg('m1'), 1, ttlMinutes: 500), maxSize: 10);
    final list = await store.pending(_t0.add(const Duration(minutes: 30)));
    expect(list.length, 1);
  });

  test('تجاوز السقف يحذف الأقدم أولًا', () async {
    await store.enqueue(_q(_msg('m1'), 1), maxSize: 2);
    await store.enqueue(_q(_msg('m2'), 2), maxSize: 2);
    await store.enqueue(_q(_msg('m3'), 3), maxSize: 2);
    final list = await store.pending(_t0.add(const Duration(minutes: 5)));
    expect(list.map((q) => q.envelope.id), ['m2', 'm3']);
  });

  test('الرسالة وACK لها مفتاحان مختلفان، وremove يحذف الرسالة فقط', () async {
    final ack = MeshEnvelope.ack(messageId: 'm1', from: 'bob', to: 'alice', at: _t0).withSig('s');
    await store.enqueue(_q(_msg('m1'), 1), maxSize: 10);
    await store.enqueue(_q(ack, 2), maxSize: 10);
    expect((await store.pending(_t0)).length, 2);

    await store.remove('m1');
    final left = await store.pending(_t0);
    expect(left.single.envelope.type, MeshEnvelopeType.ack);
  });

  test('remove لمعرّف غير موجود لا يرمي', () async {
    await store.remove('nope');
  });

  test('purge يحذف المشاهدات القديمة والطابور المنتهي فقط', () async {
    await store.markSeen('msg:old', _t0);
    await store.markSeen('msg:fresh', _t0.add(const Duration(days: 5)));
    await store.enqueue(_q(_msg('exp'), 0, ttlMinutes: 10), maxSize: 10);
    await store.enqueue(_q(_msg('live'), 0, ttlMinutes: 1000), maxSize: 10);

    final now = _t0.add(const Duration(hours: 1));
    await store.purge(seenBefore: _t0.add(const Duration(days: 2)), now: now);

    expect(await store.markSeen('msg:old', now), isTrue); // حُذف فصار جديدًا
    expect(await store.markSeen('msg:fresh', now), isFalse); // بقي
    final list = await store.pending(now);
    expect(list.map((q) => q.envelope.id), ['live']);
  });
}

void main() {
  group('InMemoryMeshStore', () => meshStoreContract(() async => InMemoryMeshStore()));

  group('DriftMeshStore', () {
    late AppDatabase db;
    // يُسجَّل قبل العقد ليُنشأ db قبل setUp الخاص به.
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    meshStoreContract(() async => DriftMeshStore(db));

    test('صف تالف يُتخطّى ويُحذف دون تعطيل الباقي', () async {
      final store = DriftMeshStore(db);
      await store.enqueue(_q(_msg('good'), 1), maxSize: 10);
      await db.into(db.meshRelayQueueTable).insert(
            MeshRelayQueueTableCompanion.insert(
              messageId: 'msg:bad',
              recipientId: 'bob',
              envelope: Uint8List.fromList([1, 2, 3]),
              ttl: 3,
              receivedAt: _t0.millisecondsSinceEpoch,
              expiresAt: _t0.add(const Duration(hours: 1)).millisecondsSinceEpoch,
            ),
          );

      final list = await store.pending(_t0);
      expect(list.map((q) => q.envelope.id), ['good']);
      final rows = await db.select(db.meshRelayQueueTable).get();
      expect(rows.map((r) => r.messageId), ['msg:good']);
    });

    test('أعمدة الجدول تحمل dedupeKey والمستلم وttl', () async {
      await DriftMeshStore(db).enqueue(_q(_msg('m1', to: 'carol'), 1), maxSize: 10);
      final row = await db.select(db.meshRelayQueueTable).getSingle();
      expect(row.messageId, 'msg:m1');
      expect(row.recipientId, 'carol');
      expect(row.ttl, 5);
    });

    test('المشاهدات تبقى بين نسختين من المتجر على نفس القاعدة', () async {
      await DriftMeshStore(db).markSeen('msg:a', _t0);
      expect(await DriftMeshStore(db).markSeen('msg:a', _t0), isFalse);
    });
  });
}

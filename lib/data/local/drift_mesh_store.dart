import 'package:drift/drift.dart';

import '../../services/mesh/mesh_envelope.dart';
import '../../services/mesh/mesh_store.dart';
import 'database.dart';

/// تخزين الـMesh الدائم على Drift: `seen_messages` و`mesh_relay_queue`.
/// عمود `messageId` في الجدولين يحمل [MeshEnvelope.dedupeKey] (`type:id`).
class DriftMeshStore implements MeshStore {
  DriftMeshStore(this._db);

  final AppDatabase _db;

  static int _ms(DateTime t) => t.millisecondsSinceEpoch;

  @override
  Future<bool> markSeen(String key, DateTime at) {
    return _db.transaction(() async {
      final existing =
          await (_db.select(_db.seenMessagesTable)..where((t) => t.messageId.equals(key))).getSingleOrNull();
      if (existing != null) return false;
      await _db.into(_db.seenMessagesTable).insert(
            SeenMessagesTableCompanion.insert(messageId: key, seenAt: _ms(at)),
          );
      return true;
    });
  }

  @override
  Future<void> enqueue(QueuedEnvelope item, {required int maxSize}) {
    final env = item.envelope;
    return _db.transaction(() async {
      await _db.into(_db.meshRelayQueueTable).insertOnConflictUpdate(
            MeshRelayQueueTableCompanion.insert(
              messageId: env.dedupeKey,
              recipientId: env.to,
              envelope: env.toBytes(),
              ttl: env.ttl,
              receivedAt: _ms(item.receivedAt),
              expiresAt: _ms(item.expiresAt),
            ),
          );

      final countExp = _db.meshRelayQueueTable.messageId.count();
      final row = await (_db.selectOnly(_db.meshRelayQueueTable)..addColumns([countExp])).getSingle();
      final overflow = (row.read(countExp) ?? 0) - maxSize;
      if (overflow <= 0) return;

      // الأقدم استلامًا يُحذف أولًا (والمعرّف يكسر التعادل ليكون الحذف حتميًا).
      final oldest = await (_db.select(_db.meshRelayQueueTable)
            ..orderBy([(t) => OrderingTerm.asc(t.receivedAt), (t) => OrderingTerm.asc(t.messageId)])
            ..limit(overflow))
          .get();
      await (_db.delete(_db.meshRelayQueueTable)..where((t) => t.messageId.isIn(oldest.map((r) => r.messageId))))
          .go();
    });
  }

  @override
  Future<List<QueuedEnvelope>> pending(DateTime now) async {
    final rows = await (_db.select(_db.meshRelayQueueTable)
          ..where((t) => t.expiresAt.isBiggerThanValue(_ms(now)))
          ..orderBy([(t) => OrderingTerm.asc(t.receivedAt), (t) => OrderingTerm.asc(t.messageId)]))
        .get();

    final result = <QueuedEnvelope>[];
    final corrupt = <String>[];
    for (final r in rows) {
      try {
        result.add(QueuedEnvelope(
          envelope: MeshEnvelope.fromBytes(r.envelope),
          receivedAt: DateTime.fromMillisecondsSinceEpoch(r.receivedAt),
          expiresAt: DateTime.fromMillisecondsSinceEpoch(r.expiresAt),
        ));
      } on MeshEnvelopeException {
        corrupt.add(r.messageId); // صف تالف لا يُعطّل بقية الطابور
      }
    }
    if (corrupt.isNotEmpty) {
      await (_db.delete(_db.meshRelayQueueTable)..where((t) => t.messageId.isIn(corrupt))).go();
    }
    return result;
  }

  @override
  Future<void> remove(String messageId) async {
    await (_db.delete(_db.meshRelayQueueTable)..where((t) => t.messageId.equals('msg:$messageId'))).go();
  }

  @override
  Future<void> purge({required DateTime seenBefore, required DateTime now}) {
    return _db.transaction(() async {
      await (_db.delete(_db.seenMessagesTable)..where((t) => t.seenAt.isSmallerThanValue(_ms(seenBefore)))).go();
      await (_db.delete(_db.meshRelayQueueTable)..where((t) => t.expiresAt.isSmallerOrEqualValue(_ms(now)))).go();
    });
  }
}

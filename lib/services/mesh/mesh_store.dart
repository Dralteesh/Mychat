import 'mesh_envelope.dart';

/// ظرف محفوظ في طابور التمرير (store-and-forward).
class QueuedEnvelope {
  const QueuedEnvelope({required this.envelope, required this.receivedAt, required this.expiresAt});

  final MeshEnvelope envelope;
  final DateTime receivedAt;
  final DateTime expiresAt;
}

/// تخزين الـMesh: معرّفات مشاهدة + طابور تمرير. يقابل جدولَي Drift:
/// `seen_messages` و`mesh_relay_queue` (docs/local_db_schema.md).
abstract class MeshStore {
  /// يسجّل المفتاح. يعيد true إن كان جديدًا (ذرّيًا)، false إن شوهد من قبل.
  Future<bool> markSeen(String key, DateTime at);

  /// يضيف للطابور (يستبدل نفس الظرف إن وُجد، المفتاح = [MeshEnvelope.dedupeKey])
  /// ويحذف الأقدم عند تجاوز [maxSize]. ملاحظة Drift: عمود messageId يحمل dedupeKey.
  Future<void> enqueue(QueuedEnvelope item, {required int maxSize});

  /// غير المنتهية الصلاحية، من الأقدم.
  Future<List<QueuedEnvelope>> pending(DateTime now);

  /// يحذف الرسالة (type=msg) ذات هذا المعرّف من الطابور عند وصول ACK لها.
  Future<void> remove(String messageId);

  /// تنظيف: يحذف المشاهدات الأقدم من [seenBefore] والطابور المنتهي قبل [now].
  Future<void> purge({required DateTime seenBefore, required DateTime now});
}

/// تنفيذ في الذاكرة للاختبارات والتشغيل المؤقت. التنفيذ الدائم على Drift يُضاف عند الدمج.
class InMemoryMeshStore implements MeshStore {
  final Map<String, DateTime> _seen = {};
  final Map<String, QueuedEnvelope> _queue = {};

  int get queueLength => _queue.length;
  bool hasQueued(String messageId) => _queue.containsKey('msg:$messageId');

  @override
  Future<bool> markSeen(String key, DateTime at) async {
    if (_seen.containsKey(key)) return false;
    _seen[key] = at;
    return true;
  }

  @override
  Future<void> enqueue(QueuedEnvelope item, {required int maxSize}) async {
    _queue[item.envelope.dedupeKey] = item;
    while (_queue.length > maxSize) {
      final oldest = _queue.values.reduce((a, b) => a.receivedAt.isBefore(b.receivedAt) ? a : b);
      _queue.remove(oldest.envelope.dedupeKey);
    }
  }

  @override
  Future<List<QueuedEnvelope>> pending(DateTime now) async {
    final list = _queue.values.where((q) => q.expiresAt.isAfter(now)).toList()
      ..sort((a, b) => a.receivedAt.compareTo(b.receivedAt));
    return list;
  }

  @override
  Future<void> remove(String messageId) async => _queue.remove('msg:$messageId');

  @override
  Future<void> purge({required DateTime seenBefore, required DateTime now}) async {
    _seen.removeWhere((_, at) => at.isBefore(seenBefore));
    _queue.removeWhere((_, q) => !q.expiresAt.isAfter(now));
  }
}

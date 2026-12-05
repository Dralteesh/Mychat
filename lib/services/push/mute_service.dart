import 'dart:async';

import '../../domain/repositories/chat_local_store.dart';
import '../../domain/repositories/mute_gateway.dart';

/// المحادثات التي حالة كتمها المحلية تخالف المجموعة البعيدة، وما يجب تطبيقه محليًا.
/// [local]: معرّف المحادثة ← هل هي مكتومة محليًا. [remote]: المعرّفات المكتومة في السحابة.
/// محادثة بعيدة الكتم غير موجودة محليًا بعد تُتجاهل (تُطبَّق عند ظهورها في القائمة المحلية).
Map<String, bool> computeMuteChanges({required Map<String, bool> local, required Set<String> remote}) {
  final out = <String, bool>{};
  local.forEach((id, muted) {
    final want = remote.contains(id);
    if (want != muted) out[id] = want;
  });
  return out;
}

/// كتم المحادثات. الكتابة إلى السحابة فقط، والحالة المحلية تتبعها (ينتقل الكتم بين الأجهزة،
/// وتعمل الكتابة دون اتصال لأن SDK يعرض الكتابات المعلّقة فورًا في البث).
class MuteService {
  MuteService({required this.uid, required MuteGateway gateway, required ChatLocalStore store})
      : _gateway = gateway,
        _store = store;

  final String uid;
  final MuteGateway _gateway;
  final ChatLocalStore _store;

  Set<String>? _remote; // null حتى أول لقطة بعيدة (لا نمسح الكتم المحلي قبلها)
  Map<String, bool> _local = const {};
  StreamSubscription<Set<String>>? _remoteSub;
  StreamSubscription<Object?>? _localSub;
  Future<void> _queue = Future<void>.value();
  bool _disposed = false;

  void start() {
    _remoteSub = _gateway.watchMuted(uid).listen(
      (set) {
        _remote = set;
        _reconcile();
      },
      onError: (_) {},
    );
    _localSub = _store.watchConversations().listen(
      (list) {
        _local = {for (final c in list) c.id: c.isMuted};
        _reconcile();
      },
      onError: (_) {},
    );
  }

  /// يعيد false عند فشل الكتابة (مثلًا رفض القواعد). لا ينتظر السحابة دون اتصال في الواجهة:
  /// استدعِه بـunawaited.
  Future<bool> setMuted(String conversationId, bool muted) async {
    try {
      await _gateway.setMuted(uid, conversationId, muted);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _reconcile() {
    final remote = _remote;
    if (remote == null || _disposed) return;
    final changes = computeMuteChanges(local: _local, remote: remote);
    if (changes.isEmpty) return;
    _queue = _queue.then((_) async {
      for (final e in changes.entries) {
        if (_disposed) return;
        await _store.setMuted(e.key, e.value);
      }
    }).catchError((_) {});
  }

  Future<void> dispose() async {
    _disposed = true;
    await _remoteSub?.cancel();
    await _localSub?.cancel();
  }
}

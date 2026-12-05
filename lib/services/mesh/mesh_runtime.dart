import 'dart:async';

enum MeshRuntimeState { stopped, starting, running, permissionDenied, failed }

/// طلب أذونات الاتصال القريب. التنفيذ الحقيقي في features/mesh/mesh_permissions.dart.
abstract class MeshPermissions {
  /// true إن مُنحت كل الأذونات اللازمة.
  Future<bool> ensure();
}

/// يُبقي التطبيق حيًّا في الخلفية (خدمة أمامية بإشعار دائم). التنفيذ الحقيقي:
/// features/mesh/foreground_keep_alive.dart. فشله لا يمنع الـMesh (يعمل والتطبيق مفتوح).
abstract class MeshKeepAlive {
  Future<void> start();
  Future<void> stop();
}

/// يدير دورة تشغيل الـMesh: أذونات ← خدمة أمامية ← تشغيل الخدمة ← متابعة عدد الأقران.
/// منطق خالص (كل الاعتمادات حُقنت) فيُختبر دون Flutter. آمن للاستدعاء المتكرر.
class MeshRuntime {
  MeshRuntime({
    required MeshPermissions permissions,
    required Future<void> Function() startService,
    required Future<void> Function() stopService,
    required Stream<Set<String>> peers,
    required void Function(int count) onPeerCount,
    required void Function(MeshRuntimeState state) onState,
    MeshKeepAlive? keepAlive,
  })  : _keepAlive = keepAlive,
        _permissions = permissions,
        _startService = startService,
        _stopService = stopService,
        _peers = peers,
        _onPeerCount = onPeerCount,
        _onState = onState;

  final MeshKeepAlive? _keepAlive;
  final MeshPermissions _permissions;
  final Future<void> Function() _startService;
  final Future<void> Function() _stopService;
  final Stream<Set<String>> _peers;
  final void Function(int) _onPeerCount;
  final void Function(MeshRuntimeState) _onState;

  MeshRuntimeState _state = MeshRuntimeState.stopped;
  StreamSubscription<Set<String>>? _sub;
  bool _busy = false;
  bool _closed = false;

  MeshRuntimeState get state => _state;

  void _set(MeshRuntimeState s) {
    _state = s;
    if (!_closed) _onState(s);
  }

  /// يشغّل الـMesh إن لم يكن يعمل. يعيد الحالة النهائية.
  Future<MeshRuntimeState> start() async {
    if (_closed || _busy || _state == MeshRuntimeState.running) return _state;
    _busy = true;
    _set(MeshRuntimeState.starting);
    try {
      if (!await _permissions.ensure()) {
        _set(MeshRuntimeState.permissionDenied);
        return _state;
      }
      if (_closed) return _state;
      // الخدمة الأمامية بعد الأذونات (أندرويد 14 يشترط منح أذونات البلوتوث قبلها).
      try {
        await _keepAlive?.start();
      } catch (_) {}
      if (_closed) {
        await _stopAll();
        return _state;
      }
      await _startService();
      if (_closed) {
        await _stopAll();
        return _state;
      }
      _sub = _peers.listen((p) {
        if (!_closed) _onPeerCount(p.length);
      });
      _set(MeshRuntimeState.running);
    } catch (_) {
      await _sub?.cancel();
      _sub = null;
      await _stopAll();
      _set(MeshRuntimeState.failed);
    } finally {
      _busy = false;
    }
    return _state;
  }

  /// إيقاف يدوي (يمكن البدء بعده من جديد).
  Future<void> stop() async {
    if (_state == MeshRuntimeState.stopped) return;
    await _sub?.cancel();
    _sub = null;
    await _stopAll();
    if (!_closed) _onPeerCount(0);
    _set(MeshRuntimeState.stopped);
  }

  /// عند التخلص من المزوّد: يوقف الخدمة دون إشعار أحد (المزوّدات قد تكون قد أُتلفت).
  Future<void> dispose() async {
    _closed = true;
    await _sub?.cancel();
    _sub = null;
    if (_state == MeshRuntimeState.running) await _stopAll();
    _state = MeshRuntimeState.stopped;
  }

  Future<void> _stopAll() async {
    try {
      await _stopService();
    } catch (_) {}
    try {
      await _keepAlive?.stop();
    } catch (_) {}
  }
}

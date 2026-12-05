import 'dart:async';

/// وضع استهلاك الطاقة للـMesh (يختاره المستخدم لاحقًا من الإعدادات).
enum MeshPowerMode {
  /// يعمل دائمًا (السلوك الحالي، أعلى استهلاك).
  always,

  /// يعمل عند الحاجة فقط: بلا إنترنت، أو وُجد أقران، أو توجد رسائل معلّقة، أو نشاط حديث.
  smart,

  /// متوقف.
  off,
}

/// معطيات القرار. كلها قابلة للحقن فيُختبر القرار دون Flutter.
class MeshPowerInputs {
  const MeshPowerInputs({
    required this.mode,
    required this.hasInternet,
    required this.peerCount,
    required this.pendingCount,
    required this.recentActivity,
  });

  final MeshPowerMode mode;
  final bool hasInternet;
  final int peerCount;

  /// رسائل صادرة معلّقة (pending) أو في طابور الترحيل.
  final int pendingCount;

  /// وصلت أو أُرسلت رسالة مؤخرًا (يحدّدها المستدعي بنافذة قصيرة).
  final bool recentActivity;
}

class MeshPowerPolicy {
  const MeshPowerPolicy._();

  /// هل يلزم تشغيل الـMesh الآن (قبل أي مهلة تهدئة)؟
  static bool wantRun(MeshPowerInputs i) {
    switch (i.mode) {
      case MeshPowerMode.always:
        return true;
      case MeshPowerMode.off:
        return false;
      case MeshPowerMode.smart:
        return !i.hasInternet || i.peerCount > 0 || i.pendingCount > 0 || i.recentActivity;
    }
  }
}

typedef TimerFactory = Timer Function(Duration d, void Function() cb);

/// يطبّق [MeshPowerPolicy] على تشغيل/إيقاف الـMesh مع تهدئة:
/// التشغيل فوري، أما الإيقاف الذكي فبعد [idleGrace] متواصلة من عدم الحاجة (يمنع التذبذب عند انقطاع لحظي).
/// وضع `off` يوقف فورًا.
class MeshPowerController {
  MeshPowerController({
    required Future<void> Function() start,
    required Future<void> Function() stop,
    this.idleGrace = const Duration(minutes: 5),
    TimerFactory? timerFactory,
  })  : _start = start,
        _stop = stop,
        _timer = timerFactory ?? ((d, cb) => Timer(d, cb));

  final Future<void> Function() _start;
  final Future<void> Function() _stop;
  final Duration idleGrace;
  final TimerFactory _timer;

  MeshPowerInputs? _inputs;
  Timer? _idleTimer;
  bool _running = false;
  bool _disposed = false;

  bool get isRunning => _running;

  /// يُستدعى عند أي تغيّر في المعطيات (اتصال، أقران، معلّقات، وضع).
  void update(MeshPowerInputs inputs) {
    if (_disposed) return;
    _inputs = inputs;
    if (MeshPowerPolicy.wantRun(inputs)) {
      _cancelIdle();
      if (!_running) {
        _running = true;
        unawaited(_start());
      }
      return;
    }
    if (!_running) return;
    if (inputs.mode == MeshPowerMode.off) {
      _stopNow();
    } else {
      _idleTimer ??= _timer(idleGrace, _onIdle);
    }
  }

  void dispose() {
    _disposed = true;
    _cancelIdle();
  }

  void _onIdle() {
    _idleTimer = null;
    final i = _inputs;
    if (_disposed || !_running || i == null) return;
    if (!MeshPowerPolicy.wantRun(i)) _stopNow(); // عادت الحاجة أثناء الانتظار: لم نصل هنا أصلًا
  }

  void _stopNow() {
    _cancelIdle();
    _running = false;
    unawaited(_stop());
  }

  void _cancelIdle() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }
}

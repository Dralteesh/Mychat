import 'dart:async';

import '../../domain/entities/device_registration.dart';
import '../../domain/repositories/device_gateway.dart';
import 'push_token_source.dart';

/// معرّف الجهاز الثابت (يبقى بين تشغيلات التطبيق).
abstract class DeviceIdStore {
  String? read();
  Future<void> write(String id);
}

/// يسجّل رمز إشعارات هذا الجهاز في السحابة ويحدّثه عند تجدده.
///
/// - لا يسجّل إن رُفض الإذن.
/// - لا يكتب إن لم يتغيّر الرمز منذ آخر نجاح.
/// - فشل الكتابة (شبكة) لا يُفقد الرمز: يُعاد بـ [retryPending].
/// - الكتابات متسلسلة فآخر رمز هو الذي يبقى دائمًا.
class DeviceRegistrationService {
  DeviceRegistrationService({
    required this.uid,
    required PushTokenSource tokens,
    required DeviceGateway gateway,
    required DeviceIdStore ids,
    required this.platform,
    required String Function() newId,
  })  : _tokens = tokens,
        _gateway = gateway,
        _ids = ids,
        _newId = newId;

  final String uid;
  final String platform;
  final PushTokenSource _tokens;
  final DeviceGateway _gateway;
  final DeviceIdStore _ids;
  final String Function() _newId;

  StreamSubscription<String>? _refreshSub;
  Future<void> _queue = Future.value();
  String? _deviceId;
  String? _lastRegistered;
  String? _pending;
  bool _started = false;
  bool _stopped = false;

  /// المعرّف الحالي (بعد start).
  String? get deviceId => _deviceId;

  Future<void> start() async {
    if (_started || _stopped) return;
    _started = true;

    var id = _ids.read();
    if (id == null || id.isEmpty) {
      id = _newId();
      await _ids.write(id);
    }
    _deviceId = id;

    if (!await _tokens.requestPermission()) return;
    if (_stopped) return;

    _refreshSub = _tokens.onTokenRefresh.listen(_enqueue);
    final token = await _tokens.getToken();
    if (token != null) _enqueue(token);
    await _queue;
  }

  /// يعيد محاولة آخر رمز لم يُكتب (يُستدعى عند عودة الاتصال).
  Future<void> retryPending() {
    final p = _pending;
    if (p != null) _enqueue(p);
    return _queue;
  }

  /// عند تسجيل الخروج: يحذف مستند الجهاز والرمز ويوقف التسجيل.
  Future<void> unregister() async {
    _stopped = true;
    await _refreshSub?.cancel();
    _refreshSub = null;
    await _queue;
    final id = _deviceId;
    if (id != null) {
      try {
        await _gateway.delete(uid, id);
      } catch (_) {/* المستند يبقى؛ الرمز يُحذف أدناه فيتوقف الإرسال إليه */}
    }
    await _tokens.deleteToken();
    _lastRegistered = null;
    _pending = null;
  }

  Future<void> dispose() async {
    _stopped = true;
    await _refreshSub?.cancel();
    _refreshSub = null;
  }

  void _enqueue(String token) {
    _queue = _queue.then((_) => _register(token));
  }

  Future<void> _register(String token) async {
    final id = _deviceId;
    if (_stopped || id == null || token == _lastRegistered) return;
    try {
      await _gateway.upsert(uid, DeviceRegistration(id: id, token: token, platform: platform));
      _lastRegistered = token;
      if (_pending == token) _pending = null;
    } catch (_) {
      _pending = token;
    }
  }
}

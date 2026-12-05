import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/device_registration.dart';
import 'package:mychat/domain/repositories/device_gateway.dart';
import 'package:mychat/services/push/device_registration_service.dart';
import 'package:mychat/services/push/push_token_source.dart';

class FakeTokens implements PushTokenSource {
  bool permission = true;
  String? token = 't1';
  var permissionAsked = 0;
  var tokenAsked = 0;
  var deleted = 0;
  final refresh = StreamController<String>.broadcast();

  @override
  Future<bool> requestPermission() async {
    permissionAsked++;
    return permission;
  }

  @override
  Future<String?> getToken() async {
    tokenAsked++;
    return token;
  }

  @override
  Stream<String> get onTokenRefresh => refresh.stream;

  @override
  Future<void> deleteToken() async => deleted++;
}

class FakeGateway implements DeviceGateway {
  final upserts = <DeviceRegistration>[];
  final deletes = <String>[];
  Object? upsertError;
  Completer<void>? gate; // لإبطاء الكتابة الأولى

  @override
  Future<void> upsert(String uid, DeviceRegistration device) async {
    final g = gate;
    if (g != null) {
      gate = null;
      await g.future;
    }
    if (upsertError != null) throw upsertError!;
    upserts.add(device);
  }

  @override
  Future<void> delete(String uid, String deviceId) async => deletes.add('$uid/$deviceId');
}

class MemIds implements DeviceIdStore {
  String? value;

  @override
  String? read() => value;

  @override
  Future<void> write(String id) async => value = id;
}

void main() {
  late FakeTokens tokens;
  late FakeGateway gateway;
  late MemIds ids;
  var n = 0;

  setUp(() {
    tokens = FakeTokens();
    gateway = FakeGateway();
    ids = MemIds();
    n = 0;
  });

  DeviceRegistrationService make() => DeviceRegistrationService(
        uid: 'me',
        tokens: tokens,
        gateway: gateway,
        ids: ids,
        platform: 'android',
        newId: () => 'dev${++n}',
      );

  test('start: يولّد معرّفًا ثابتًا ويسجّل الرمز', () async {
    final s = make();
    await s.start();
    expect(ids.value, 'dev1');
    expect(gateway.upserts, [const DeviceRegistration(id: 'dev1', token: 't1', platform: 'android')]);
    await s.dispose();
  });

  test('معرّف محفوظ يُعاد استخدامه عبر نسخة جديدة', () async {
    ids.value = 'saved';
    final s = make();
    await s.start();
    expect(s.deviceId, 'saved');
    expect(gateway.upserts.single.id, 'saved');
    expect(n, 0);
    await s.dispose();
  });

  test('start مرتين لا يكرّر العمل', () async {
    final s = make();
    await s.start();
    await s.start();
    expect(tokens.permissionAsked, 1);
    expect(gateway.upserts, hasLength(1));
    await s.dispose();
  });

  test('الإذن مرفوض: لا طلب للرمز ولا تسجيل', () async {
    tokens.permission = false;
    final s = make();
    await s.start();
    expect(tokens.tokenAsked, 0);
    expect(gateway.upserts, isEmpty);
    // لا استماع للتجدد أيضًا.
    tokens.refresh.add('t2');
    await pumpEventQueue();
    expect(gateway.upserts, isEmpty);
    await s.dispose();
  });

  test('تجدد الرمز يكتب الجديد فقط ولا يكرّر نفس الرمز', () async {
    final s = make();
    await s.start();
    tokens.refresh.add('t1'); // نفس الرمز
    tokens.refresh.add('t2');
    await pumpEventQueue();
    expect(gateway.upserts.map((d) => d.token), ['t1', 't2']);
    await s.dispose();
  });

  test('لا رمز عند البداية (بلا Google): يُسجَّل لاحقًا عند وصوله', () async {
    tokens.token = null;
    final s = make();
    await s.start();
    expect(gateway.upserts, isEmpty);
    tokens.refresh.add('late');
    await pumpEventQueue();
    expect(gateway.upserts.single.token, 'late');
    await s.dispose();
  });

  test('فشل الكتابة: لا يضيع الرمز، وretryPending ينجحه مرة واحدة', () async {
    gateway.upsertError = Exception('offline');
    final s = make();
    await s.start();
    expect(gateway.upserts, isEmpty);

    gateway.upsertError = null;
    await s.retryPending();
    expect(gateway.upserts.map((d) => d.token), ['t1']);

    await s.retryPending(); // لا شيء معلّق الآن
    expect(gateway.upserts, hasLength(1));
    await s.dispose();
  });

  test('ترتيب الكتابة: t1 ثم t2 حتى لو بُطّئت الأولى', () async {
    final gate = Completer<void>();
    gateway.gate = gate;
    final s = make();
    final started = s.start();
    await pumpEventQueue();
    tokens.refresh.add('t2');
    await pumpEventQueue();
    expect(gateway.upserts, isEmpty, reason: 'الأولى معلّقة والثانية تنتظر دورها');

    gate.complete();
    await started;
    await pumpEventQueue();
    expect(gateway.upserts.map((d) => d.token), ['t1', 't2']);
    await s.dispose();
  });

  test('unregister: يحذف المستند والرمز ويتجاهل أي تجدد بعده', () async {
    final s = make();
    await s.start();
    await s.unregister();
    expect(gateway.deletes, ['me/dev1']);
    expect(tokens.deleted, 1);

    tokens.refresh.add('t9');
    await pumpEventQueue();
    expect(gateway.upserts.map((d) => d.token), ['t1']);
    // start بعد unregister لا يعيد التسجيل.
    await s.start();
    expect(gateway.upserts, hasLength(1));
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/mesh/mesh_runtime.dart';

class _Perms implements MeshPermissions {
  bool grant = true;
  int calls = 0;
  Completer<bool>? gate;

  @override
  Future<bool> ensure() async {
    calls++;
    return gate != null ? gate!.future : grant;
  }
}

class _KeepAlive implements MeshKeepAlive {
  _KeepAlive(this.log);
  final List<String> log;
  Object? startError;

  @override
  Future<void> start() async {
    log.add('keepAlive.start');
    if (startError != null) throw startError!;
  }

  @override
  Future<void> stop() async => log.add('keepAlive.stop');
}

void main() {
  late _Perms perms;
  late StreamController<Set<String>> peers;
  late List<MeshRuntimeState> states;
  late List<int> counts;
  late int starts;
  late int stops;
  Object? startError;
  late MeshRuntime rt;

  setUp(() {
    perms = _Perms();
    peers = StreamController<Set<String>>.broadcast();
    states = [];
    counts = [];
    starts = 0;
    stops = 0;
    startError = null;
    rt = MeshRuntime(
      permissions: perms,
      startService: () async {
        starts++;
        if (startError != null) throw startError!;
      },
      stopService: () async => stops++,
      peers: peers.stream,
      onPeerCount: counts.add,
      onState: states.add,
    );
  });

  tearDown(() => peers.close());

  test('نجاح: starting ثم running، وعدد الأقران يُمرَّر', () async {
    expect(await rt.start(), MeshRuntimeState.running);
    expect(states, [MeshRuntimeState.starting, MeshRuntimeState.running]);
    expect(starts, 1);

    peers.add({'a'});
    peers.add({'a', 'b'});
    await Future<void>.delayed(Duration.zero);
    expect(counts, [1, 2]);
  });

  test('الاستدعاء المتكرر لا يعيد التشغيل', () async {
    await rt.start();
    expect(await rt.start(), MeshRuntimeState.running);
    expect(starts, 1);
    expect(perms.calls, 1);
  });

  test('استدعاءان متزامنان: تشغيل واحد', () async {
    perms.gate = Completer<bool>();
    final a = rt.start();
    final b = rt.start(); // أثناء الانتظار: يعيد الحالة الحالية دون بدء ثانٍ
    expect(await b, MeshRuntimeState.starting);
    perms.gate!.complete(true);
    expect(await a, MeshRuntimeState.running);
    expect(starts, 1);
    expect(perms.calls, 1);
  });

  test('رفض الأذونات: permissionDenied دون تشغيل، ويمكن المحاولة بعد المنح', () async {
    perms.grant = false;
    expect(await rt.start(), MeshRuntimeState.permissionDenied);
    expect(starts, 0);
    expect(states.last, MeshRuntimeState.permissionDenied);

    perms.grant = true;
    expect(await rt.start(), MeshRuntimeState.running);
    expect(starts, 1);
  });

  test('فشل تشغيل الخدمة: failed ويُوقف ما بدأ، وتنجح المحاولة التالية', () async {
    startError = Exception('bluetooth off');
    expect(await rt.start(), MeshRuntimeState.failed);
    expect(stops, 1);

    startError = null;
    expect(await rt.start(), MeshRuntimeState.running);
    expect(starts, 2);
  });

  test('الإيقاف: يصفّر الأقران ويوقف الخدمة ويمكن البدء مجددًا', () async {
    await rt.start();
    peers.add({'a'});
    await Future<void>.delayed(Duration.zero);

    await rt.stop();
    expect(rt.state, MeshRuntimeState.stopped);
    expect(counts.last, 0);
    expect(stops, 1);

    peers.add({'z'}); // بعد الإيقاف: لا يُستمع
    await Future<void>.delayed(Duration.zero);
    expect(counts.last, 0);

    expect(await rt.start(), MeshRuntimeState.running);
  });

  test('stop دون تشغيل لا يفعل شيئًا', () async {
    await rt.stop();
    expect(stops, 0);
    expect(states, isEmpty);
  });

  test('dispose أثناء انتظار الأذونات: لا تشغيل ولا إشعارات بعده', () async {
    perms.gate = Completer<bool>();
    final f = rt.start();
    await rt.dispose();
    final notified = states.length;
    perms.gate!.complete(true);
    await f;
    expect(starts, 0);
    expect(states.length, notified);
  });

  test('dispose أثناء تشغيل الخدمة: توقَّف ولا إشعار', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    rt = MeshRuntime(
      permissions: perms,
      startService: () async {
        starts++;
        started.complete();
        await release.future;
      },
      stopService: () async => stops++,
      peers: peers.stream,
      onPeerCount: counts.add,
      onState: states.add,
    );
    final f = rt.start();
    await started.future;
    await rt.dispose();
    final notified = states.length;
    release.complete();
    await f;
    expect(stops, 1);
    expect(states.length, notified);
  });

  test('dispose بعد التشغيل يوقف الخدمة دون استدعاء onPeerCount/onState', () async {
    await rt.start();
    final stateCalls = states.length;
    final countCalls = counts.length;
    await rt.dispose();
    expect(stops, 1);
    expect(states.length, stateCalls);
    expect(counts.length, countCalls);
    expect(await rt.start(), MeshRuntimeState.stopped); // مغلق نهائيًا
    expect(starts, 1);
  });

  group('الخدمة الأمامية (keepAlive)', () {
    late List<String> log;
    late _KeepAlive keep;

    MeshRuntime build({Object? serviceError}) => MeshRuntime(
          permissions: perms,
          keepAlive: keep,
          startService: () async {
            log.add('service.start');
            if (serviceError != null) throw serviceError;
          },
          stopService: () async => log.add('service.stop'),
          peers: peers.stream,
          onPeerCount: counts.add,
          onState: states.add,
        );

    setUp(() {
      log = [];
      keep = _KeepAlive(log);
    });

    test('تبدأ بعد الأذونات وقبل خدمة Nearby، وتتوقف مع الإيقاف', () async {
      final r = build();
      await r.start();
      expect(log, ['keepAlive.start', 'service.start']);
      await r.stop();
      expect(log, ['keepAlive.start', 'service.start', 'service.stop', 'keepAlive.stop']);
    });

    test('رفض الأذونات: لا تبدأ', () async {
      perms.grant = false;
      await build().start();
      expect(log, isEmpty);
    });

    test('فشلها لا يمنع الـMesh', () async {
      keep.startError = Exception('foreground not allowed');
      final r = build();
      expect(await r.start(), MeshRuntimeState.running);
      expect(log, ['keepAlive.start', 'service.start']);
    });

    test('فشل خدمة Nearby يوقف الخدمة الأمامية أيضًا', () async {
      final r = build(serviceError: Exception('bluetooth off'));
      expect(await r.start(), MeshRuntimeState.failed);
      expect(log.last, 'keepAlive.stop');
      expect(log, contains('service.stop'));
    });

    test('dispose أثناء التشغيل يوقفها', () async {
      final r = build();
      await r.start();
      await r.dispose();
      expect(log.last, 'keepAlive.stop');
    });

    test('dispose أثناء انتظار الأذونات: لا تبدأ أبدًا', () async {
      perms.gate = Completer<bool>();
      final r = build();
      final f = r.start();
      await r.dispose();
      perms.gate!.complete(true);
      await f;
      expect(log, isEmpty);
    });
  });
}


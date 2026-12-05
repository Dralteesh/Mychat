import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/mesh/mesh_power.dart';

class _FakeTimer implements Timer {
  _FakeTimer(this.cb);
  final void Function() cb;
  bool cancelled = false;
  bool fired = false;

  @override
  void cancel() => cancelled = true;
  @override
  bool get isActive => !cancelled && !fired;
  @override
  int get tick => fired ? 1 : 0;

  void fire() {
    if (cancelled || fired) return;
    fired = true;
    cb();
  }
}

MeshPowerInputs inputs({
  MeshPowerMode mode = MeshPowerMode.smart,
  bool internet = true,
  int peers = 0,
  int pending = 0,
  bool recent = false,
}) =>
    MeshPowerInputs(mode: mode, hasInternet: internet, peerCount: peers, pendingCount: pending, recentActivity: recent);

void main() {
  group('MeshPowerPolicy', () {
    test('always وoff', () {
      expect(MeshPowerPolicy.wantRun(inputs(mode: MeshPowerMode.always)), isTrue);
      expect(MeshPowerPolicy.wantRun(inputs(mode: MeshPowerMode.off, internet: false, peers: 3)), isFalse);
    });

    test('smart: متصل بلا حاجة = لا تشغيل', () {
      expect(MeshPowerPolicy.wantRun(inputs()), isFalse);
    });

    test('smart: كل سبب وحده يكفي', () {
      expect(MeshPowerPolicy.wantRun(inputs(internet: false)), isTrue);
      expect(MeshPowerPolicy.wantRun(inputs(peers: 1)), isTrue);
      expect(MeshPowerPolicy.wantRun(inputs(pending: 2)), isTrue);
      expect(MeshPowerPolicy.wantRun(inputs(recent: true)), isTrue);
    });
  });

  group('MeshPowerController', () {
    late int starts;
    late int stops;
    late List<_FakeTimer> timers;
    late MeshPowerController c;

    setUp(() {
      starts = 0;
      stops = 0;
      timers = [];
      c = MeshPowerController(
        start: () async => starts++,
        stop: () async => stops++,
        idleGrace: const Duration(minutes: 5),
        timerFactory: (d, cb) {
          final t = _FakeTimer(cb);
          timers.add(t);
          return t;
        },
      );
    });

    test('التشغيل فوري ولا يتكرر', () {
      c.update(inputs(internet: false));
      c.update(inputs(internet: false, peers: 2));
      expect(starts, 1);
      expect(c.isRunning, isTrue);
    });

    test('smart: الإيقاف بعد التهدئة فقط', () {
      c.update(inputs(internet: false));
      c.update(inputs()); // عاد الإنترنت ولا حاجة
      expect(stops, 0);
      expect(timers, hasLength(1));
      timers.single.fire();
      expect(stops, 1);
      expect(c.isRunning, isFalse);
    });

    test('عودة الحاجة أثناء التهدئة تلغي الإيقاف', () {
      c.update(inputs(internet: false));
      c.update(inputs());
      c.update(inputs(peers: 1));
      expect(timers.single.cancelled, isTrue);
      timers.single.fire();
      expect(stops, 0);
      expect(c.isRunning, isTrue);
    });

    test('تحديثات متكررة بلا حاجة لا تنشئ مؤقتات إضافية', () {
      c.update(inputs(internet: false));
      c.update(inputs());
      c.update(inputs());
      c.update(inputs());
      expect(timers, hasLength(1));
    });

    test('بلا حاجة ومتوقف أصلًا: لا شيء', () {
      c.update(inputs());
      expect(starts, 0);
      expect(stops, 0);
      expect(timers, isEmpty);
    });

    test('off يوقف فورًا دون تهدئة', () {
      c.update(inputs(mode: MeshPowerMode.always));
      c.update(inputs(mode: MeshPowerMode.off));
      expect(stops, 1);
      expect(timers, isEmpty);
      expect(c.isRunning, isFalse);
    });

    test('بعد الإيقاف يعود التشغيل عند انقطاع الإنترنت', () {
      c.update(inputs(internet: false));
      c.update(inputs());
      timers.single.fire();
      c.update(inputs(internet: false));
      expect(starts, 2);
      expect(c.isRunning, isTrue);
    });

    test('dispose يلغي المؤقت ويتجاهل التحديثات', () {
      c.update(inputs(internet: false));
      c.update(inputs());
      c.dispose();
      expect(timers.single.cancelled, isTrue);
      c.update(inputs(peers: 5));
      expect(starts, 1);
    });
  });
}

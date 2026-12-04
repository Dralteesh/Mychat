import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/constants/mesh_constants.dart';
import 'package:mychat/services/mesh/mesh_envelope.dart';
import 'package:mychat/services/mesh/mesh_link.dart';
import 'package:mychat/services/mesh/mesh_router.dart';
import 'package:mychat/services/mesh/mesh_store.dart';

import 'mesh_test_helpers.dart';

/// وصلة تربط موجّهين مباشرة لمحاكاة شبكة كاملة.
class WireLink implements MeshLink {
  WireLink(this.owner);
  final String owner;
  final Map<String, MeshRouter Function()> wires = {};

  @override
  Set<String> get connectedPeerIds => wires.keys.toSet();

  @override
  Future<bool> send(String peerId, Uint8List bytes) async {
    final target = wires[peerId];
    if (target == null) return false;
    await target().handleIncoming(bytes, fromPeer: owner);
    return true;
  }
}

class Node {
  Node(this.uid, DateTime Function() clock, {Future<bool> Function(MeshEnvelope)? accept}) {
    link = WireLink(uid);
    router = MeshRouter(
      myUid: uid,
      store: store,
      link: link,
      signer: FakeSigner(uid),
      clock: clock,
      onMessageForMe: (e) async {
        received.add(e);
        return accept == null ? true : accept(e);
      },
      onAck: acks.add,
      onDrop: (r, id) => drops.add(r),
    );
  }

  final String uid;
  final store = InMemoryMeshStore();
  late final WireLink link;
  late final MeshRouter router;
  final received = <MeshEnvelope>[];
  final acks = <String>[];
  final drops = <MeshDrop>[];
}

void connect(Node a, Node b) {
  a.link.wires[b.uid] = () => b.router;
  b.link.wires[a.uid] = () => a.router;
}

MeshEnvelope msg(String id, String from, String to, DateTime at, {int ttl = MeshConstants.defaultTtl}) =>
    MeshEnvelope.message(id: id, from: from, to: to, at: at, nonce: 'n', ciphertext: 'secret', ttl: ttl);

void main() {
  late DateTime now;
  DateTime clock() => now;

  setUp(() => now = DateTime(2026, 1, 1, 12));

  group('مسار مباشر', () {
    test('أ→ب متصلان: تسليم ثم ACK يصل لأ', () async {
      final a = Node('a', clock), b = Node('b', clock);
      connect(a, b);
      final sentNow = await a.router.send(msg('m1', 'a', 'b', now));
      expect(sentNow, isTrue);
      expect(b.received.single.id, 'm1');
      expect(a.acks, ['m1']);
      expect(a.store.hasQueued('m1'), isFalse, reason: 'ACK يحذف الرسالة من الطابور');
    });

    test('بلا أقران: لا إرسال لكن تبقى في الطابور، وتُفرَّغ عند اتصال القرين', () async {
      final a = Node('a', clock), b = Node('b', clock);
      expect(await a.router.send(msg('m1', 'a', 'b', now)), isFalse);
      expect(a.store.hasQueued('m1'), isTrue);

      connect(a, b);
      await a.router.onPeerConnected('b');
      expect(b.received.single.id, 'm1');
      expect(a.acks, ['m1']);
    });

    test('send يرفض ظرفًا من مرسل آخر', () {
      final a = Node('a', clock);
      expect(() => a.router.send(msg('m1', 'x', 'b', now)), throwsArgumentError);
    });

    test('onMessageForMe يعيد false (فشل فك التشفير): لا ACK', () async {
      final a = Node('a', clock), b = Node('b', clock, accept: (_) async => false);
      connect(a, b);
      await a.router.send(msg('m1', 'a', 'b', now));
      expect(a.acks, isEmpty);
    });
  });

  group('رفض الظروف', () {
    test('المكرر يُتجاهل: تسليم واحد وACK واحد', () async {
      final a = Node('a', clock), b = Node('b', clock);
      connect(a, b);
      final env = msg('m1', 'a', 'b', now);
      await a.router.send(env);
      // أعد إرسال نفس البايتات
      final signed = env.withSig(await FakeSigner('a').sign(env.signingBytes()));
      await b.router.handleIncoming(signed.toBytes(), fromPeer: 'a');
      expect(b.received, hasLength(1));
      expect(b.drops, contains(MeshDrop.duplicate));
    });

    test('توقيع مزوَّر يُرفض ولا "يحرق" المعرّف الحقيقي', () async {
      final b = Node('b', clock);
      final forged = msg('m1', 'a', 'b', now).withSig('sig:a:wrong');
      await b.router.handleIncoming(forged.toBytes(), fromPeer: 'mallory');
      expect(b.received, isEmpty);
      expect(b.drops, [MeshDrop.badSignature]);

      final real = msg('m1', 'a', 'b', now);
      final ok = real.withSig(await FakeSigner('a').sign(real.signingBytes()));
      await b.router.handleIncoming(ok.toBytes(), fromPeer: 'a');
      expect(b.received.single.id, 'm1');
    });

    test('تعديل ciphertext بعد التوقيع يُرفض', () async {
      final b = Node('b', clock);
      final e = msg('m1', 'a', 'b', now);
      final sig = await FakeSigner('a').sign(e.signingBytes());
      final tampered = MeshEnvelope(
        type: e.type, id: e.id, from: e.from, to: e.to, ts: e.ts, ttl: e.ttl,
        nonce: e.nonce, ciphertext: 'evil', sig: sig,
      );
      await b.router.handleIncoming(tampered.toBytes(), fromPeer: 'a');
      expect(b.received, isEmpty);
      expect(b.drops, [MeshDrop.badSignature]);
    });

    test('بيانات تالفة تُتجاهل دون استثناء', () async {
      final b = Node('b', clock);
      await b.router.handleIncoming(Uint8List.fromList([1, 2, 3]), fromPeer: 'x');
      expect(b.drops, [MeshDrop.malformed]);
    });

    test('ظرف أقدم من مدة الصلاحية يُرفض', () async {
      final b = Node('b', clock);
      final old = msg('m1', 'a', 'b', now.subtract(MeshConstants.relayExpiry + const Duration(minutes: 1)));
      final signed = old.withSig(await FakeSigner('a').sign(old.signingBytes()));
      await b.router.handleIncoming(signed.toBytes(), fromPeer: 'a');
      expect(b.drops, [MeshDrop.stale]);
      expect(b.received, isEmpty);
    });
  });

  group('التمرير', () {
    test('أ→ج عبر ب: تسليم ثم ACK يعود عبر ب', () async {
      final a = Node('a', clock), b = Node('b', clock), c = Node('c', clock);
      connect(a, b);
      connect(b, c);
      await a.router.send(msg('m1', 'a', 'c', now));
      expect(c.received.single.id, 'm1');
      expect(b.received, isEmpty, reason: 'الوسيط لا يسلّم لنفسه');
      expect(a.acks, ['m1']);
      expect(b.store.hasQueued('m1'), isFalse, reason: 'مرور ACK يحذفها من طابور الوسيط');
    });

    test('الوسيط ينقص ttl ويزيد hop', () async {
      final b = Node('b', clock);
      final c = FakeLink()..peers.add('c');
      final relay = MeshRouter(
        myUid: 'b', store: b.store, link: c, signer: FakeSigner('b'), clock: clock,
        onMessageForMe: (_) async => true,
      );
      final e = msg('m1', 'a', 'c', now, ttl: 3);
      final signed = e.withSig(await FakeSigner('a').sign(e.signingBytes()));
      await relay.handleIncoming(signed.toBytes(), fromPeer: 'a');
      final out = MeshEnvelope.fromBytes(c.sent.single.bytes);
      expect(out.ttl, 2);
      expect(out.hop, 1);
      expect(out.sig, signed.sig, reason: 'التوقيع سليم بعد التمرير');
    });

    test('لا يُعاد الظرف لمن أرسله ولا للمرسل الأصلي', () async {
      final link = FakeLink()..peers.addAll(['a', 'x', 'y']);
      final r = MeshRouter(
        myUid: 'b', store: InMemoryMeshStore(), link: link, signer: FakeSigner('b'), clock: clock,
        onMessageForMe: (_) async => true,
      );
      final e = msg('m1', 'a', 'z', now);
      final signed = e.withSig(await FakeSigner('a').sign(e.signingBytes()));
      await r.handleIncoming(signed.toBytes(), fromPeer: 'x');
      expect(link.sent.map((s) => s.to).toSet(), {'y'});
    });

    test('ttl=0 وليس لي: يُسقَط ولا يُخزَّن', () async {
      final b = Node('b', clock);
      final e = msg('m1', 'a', 'z', now, ttl: 0);
      final signed = e.withSig(await FakeSigner('a').sign(e.signingBytes()));
      await b.router.handleIncoming(signed.toBytes(), fromPeer: 'a');
      expect(b.drops, [MeshDrop.ttlExpired]);
      expect(b.store.queueLength, 0);
    });

    test('store-and-forward: الوسيط يحمل الرسالة ثم يسلّمها عند ظهور المستلم', () async {
      final a = Node('a', clock), b = Node('b', clock), c = Node('c', clock);
      connect(a, b);
      await a.router.send(msg('m1', 'a', 'c', now));
      expect(b.store.hasQueued('m1'), isTrue);
      expect(c.received, isEmpty);

      now = now.add(const Duration(hours: 2));
      connect(b, c);
      await b.router.onPeerConnected('c');
      expect(c.received.single.id, 'm1');
      // ACK يرجع لأ (ما زال متصلًا بـب)
      expect(a.acks, ['m1']);
    });

    test('انتهاء الصلاحية: لا تُفرَّغ رسالة منتهية', () async {
      final a = Node('a', clock), b = Node('b', clock);
      await a.router.send(msg('m1', 'a', 'b', now));
      now = now.add(MeshConstants.relayExpiry + const Duration(minutes: 1));
      connect(a, b);
      await a.router.onPeerConnected('b');
      expect(b.received, isEmpty);
    });

    test('سقف الطابور: الأقدم يُحذف أولًا', () async {
      final store = InMemoryMeshStore();
      for (var i = 0; i < MeshConstants.maxRelayQueue + 3; i++) {
        final e = msg('m$i', 'a', 'z', now);
        await store.enqueue(
          QueuedEnvelope(
            envelope: e,
            receivedAt: now.add(Duration(seconds: i)),
            expiresAt: now.add(const Duration(hours: 1)),
          ),
          maxSize: MeshConstants.maxRelayQueue,
        );
      }
      expect(store.queueLength, MeshConstants.maxRelayQueue);
      expect(store.hasQueued('m0'), isFalse);
      expect(store.hasQueued('m${MeshConstants.maxRelayQueue + 2}'), isTrue);
    });
  });

  group('تنظيف', () {
    test('cleanup يحذف المشاهدات القديمة فيُقبل المعرّف مجددًا', () async {
      final store = InMemoryMeshStore();
      expect(await store.markSeen('msg:x', now), isTrue);
      expect(await store.markSeen('msg:x', now), isFalse);
      await store.purge(seenBefore: now.add(const Duration(days: 1)), now: now);
      expect(await store.markSeen('msg:x', now), isTrue);
    });
  });
}

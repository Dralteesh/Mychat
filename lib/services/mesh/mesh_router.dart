import 'dart:async';
import 'dart:typed_data';

import '../../core/constants/mesh_constants.dart';
import 'envelope_signer.dart';
import 'mesh_envelope.dart';
import 'mesh_link.dart';
import 'mesh_store.dart';

/// سبب تجاهل ظرف وارد (للتشخيص والاختبار).
enum MeshDrop { malformed, badSignature, duplicate, ttlExpired, stale, notForUs }

/// موجّه الـMesh: منطق خالص بلا اعتماد على Flutter. القواعد في docs/mesh_protocol.md.
///
/// - يستقبل البايتات الواردة ويطبّق: dedupe ← توقيع ← تسليم/ACK ← تمرير.
/// - طابور التمرير يبقى حتى يصل ACK أو تنتهي الصلاحية، ويُفرَّغ عند اتصال أقران جدد.
class MeshRouter {
  MeshRouter({
    required this.myUid,
    required this.store,
    required this.link,
    required this.signer,
    required this.onMessageForMe,
    this.onAck,
    this.onDrop,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final String myUid;
  final MeshStore store;
  final MeshLink link;
  final EnvelopeSigner signer;

  /// يُستدعى لرسالة موجّهة لي (مفكوكة التشفير خارج الموجّه). تُرسل ACK فقط إن أعاد true.
  final Future<bool> Function(MeshEnvelope envelope) onMessageForMe;

  /// يُستدعى عند وصول ACK لرسالة أرسلتُها أنا (id = معرّف الرسالة الأصلية).
  final void Function(String messageId)? onAck;

  final void Function(MeshDrop reason, String? id)? onDrop;
  final DateTime Function() _now;

  /// يوقّع رسالتي ويرسلها. يعيد true إن خرجت فورًا إلى قرين واحد على الأقل.
  /// تبقى في الطابور في كل الأحوال حتى يصل ACK (لتُرسل عند ظهور أقران لاحقًا).
  Future<bool> send(MeshEnvelope envelope) async {
    if (envelope.from != myUid) throw ArgumentError('envelope.from must be myUid');
    final signed = envelope.withSig(await signer.sign(envelope.signingBytes()));
    await store.markSeen(signed.dedupeKey, _now());
    await _enqueue(signed);
    return _dispatch(signed, exceptPeer: null);
  }

  /// استقبال بايتات من القرين [fromPeer].
  Future<void> handleIncoming(Uint8List bytes, {required String fromPeer}) async {
    final MeshEnvelope env;
    try {
      env = MeshEnvelope.fromBytes(bytes);
    } on MeshEnvelopeException {
      onDrop?.call(MeshDrop.malformed, null);
      return;
    }

    // ظرف منتهٍ قبل أن يصلنا (ساعة المرسل غير موثوقة، فنتسامح مع المستقبل).
    final age = _now().millisecondsSinceEpoch - env.ts;
    if (age > MeshConstants.relayExpiry.inMilliseconds) {
      onDrop?.call(MeshDrop.stale, env.id);
      return;
    }

    // التحقق قبل التسجيل: ظرف مزوَّر لا يجوز أن "يحرق" المعرّف الحقيقي.
    final ok = await signer.verify(signerUid: env.from, data: env.signingBytes(), signature: env.sig);
    if (!ok) {
      onDrop?.call(MeshDrop.badSignature, env.id);
      return;
    }

    if (!await store.markSeen(env.dedupeKey, _now())) {
      onDrop?.call(MeshDrop.duplicate, env.id);
      return;
    }

    if (env.to == myUid) {
      await _deliver(env);
      return;
    }

    // وسيط: ACK يمرّ أيضًا، وعند مروره نحذف الرسالة الأصلية من طابورنا.
    if (env.type == MeshEnvelopeType.ack) await store.remove(env.id);

    if (env.ttl <= 0) {
      onDrop?.call(MeshDrop.ttlExpired, env.id);
      return;
    }
    final next = env.forwarded();
    await _enqueue(next);
    await _dispatch(next, exceptPeer: fromPeer);
  }

  /// يُستدعى عند اتصال قرين جديد: يفرّغ الطابور إليه (store-and-forward).
  Future<void> onPeerConnected(String peerId) async {
    final items = await store.pending(_now());
    for (final q in items) {
      final e = q.envelope;
      // لا نعيد الظرف لمن أرسله أصلًا.
      if (e.from == peerId) continue;
      if (e.to != peerId && e.ttl <= 0) continue;
      await link.send(peerId, e.toBytes());
    }
  }

  /// تنظيف دوري (استدعِه عند بدء التطبيق ثم كل ساعة مثلًا).
  Future<void> cleanup() => store.purge(seenBefore: _now().subtract(MeshConstants.dedupeWindow), now: _now());

  Future<void> _deliver(MeshEnvelope env) async {
    if (env.type == MeshEnvelopeType.ack) {
      await store.remove(env.id);
      onAck?.call(env.id);
      return;
    }
    final accepted = await onMessageForMe(env);
    if (!accepted) return;
    final ack = MeshEnvelope.ack(messageId: env.id, from: myUid, to: env.from, at: _now());
    final signed = ack.withSig(await signer.sign(ack.signingBytes()));
    await store.markSeen(signed.dedupeKey, _now());
    await _enqueue(signed);
    await _dispatch(signed, exceptPeer: null);
  }

  Future<void> _enqueue(MeshEnvelope e) => store.enqueue(
        QueuedEnvelope(envelope: e, receivedAt: _now(), expiresAt: _now().add(MeshConstants.relayExpiry)),
        maxSize: MeshConstants.maxRelayQueue,
      );

  /// المستلم متصل مباشرة ← إليه فقط. وإلا ← فيضان لكل الأقران (عدا المصدر).
  Future<bool> _dispatch(MeshEnvelope e, {required String? exceptPeer}) async {
    final bytes = e.toBytes();
    final peers = link.connectedPeerIds;
    if (peers.contains(e.to)) return link.send(e.to, bytes);
    if (e.ttl <= 0) return false; // لا قفزات متبقية: للمستلم مباشرة فقط

    var sent = false;
    for (final p in peers) {
      if (p == exceptPeer || p == e.from) continue;
      if (await link.send(p, bytes)) sent = true;
    }
    return sent;
  }
}

import 'dart:convert';
import 'dart:typed_data';

import '../../core/constants/mesh_constants.dart';

enum MeshEnvelopeType { msg, ack }

class MeshEnvelopeException implements FormatException {
  const MeshEnvelopeException(this.message);
  @override
  final String message;
  @override
  dynamic get source => null;
  @override
  int? get offset => null;
  @override
  String toString() => 'MeshEnvelopeException($message)';
}

/// ظرف الـMesh (docs/mesh_protocol.md). غير قابل للتعديل؛ الوسطاء يستخدمون [forwarded].
/// التوقيع يغطي الحقول الثابتة فقط (دون ttl/hop) كي يستطيع الوسيط إنقاصها دون إبطاله.
class MeshEnvelope {
  const MeshEnvelope({
    required this.type,
    required this.id,
    required this.from,
    required this.to,
    required this.ts,
    required this.ttl,
    this.hop = 0,
    this.nonce = '',
    this.ciphertext = '',
    this.sig = '',
    this.v = currentVersion,
  });

  static const currentVersion = 1;

  /// حد الحجم الآمن للـBYTES في Nearby Connections.
  static const maxBytes = 32 * 1024;

  final int v;
  final MeshEnvelopeType type;

  /// msg: معرّف الرسالة (UUID العميل). ack: معرّف الرسالة الأصلية.
  final String id;
  final String from;
  final String to;

  /// epoch ms
  final int ts;
  final int ttl;
  final int hop;
  final String nonce;
  final String ciphertext;
  final String sig;

  factory MeshEnvelope.message({
    required String id,
    required String from,
    required String to,
    required DateTime at,
    required String nonce,
    required String ciphertext,
    int ttl = MeshConstants.defaultTtl,
  }) =>
      MeshEnvelope(
        type: MeshEnvelopeType.msg,
        id: id,
        from: from,
        to: to,
        ts: at.millisecondsSinceEpoch,
        ttl: ttl,
        nonce: nonce,
        ciphertext: ciphertext,
      );

  factory MeshEnvelope.ack({
    required String messageId,
    required String from,
    required String to,
    required DateTime at,
    int ttl = MeshConstants.defaultTtl,
  }) =>
      MeshEnvelope(type: MeshEnvelopeType.ack, id: messageId, from: from, to: to, ts: at.millisecondsSinceEpoch, ttl: ttl);

  /// مفتاح منع التكرار: الرسالة وACK لها يشتركان في `id` فلا بد من التمييز.
  String get dedupeKey => '${type.name}:$id';

  MeshEnvelope withSig(String sig) => _copy(sig: sig);

  /// نسخة للتمرير: ttl-1 وhop+1.
  MeshEnvelope forwarded() => _copy(ttl: ttl - 1, hop: hop + 1);

  MeshEnvelope _copy({int? ttl, int? hop, String? sig}) => MeshEnvelope(
        v: v,
        type: type,
        id: id,
        from: from,
        to: to,
        ts: ts,
        ttl: ttl ?? this.ttl,
        hop: hop ?? this.hop,
        nonce: nonce,
        ciphertext: ciphertext,
        sig: sig ?? this.sig,
      );

  /// البايتات المُوقَّعة: ترميز JSON لقائمة، فلا التباس في الفواصل.
  Uint8List signingBytes() =>
      Uint8List.fromList(utf8.encode(jsonEncode([v, type.name, id, from, to, ts, nonce, ciphertext])));

  Uint8List toBytes() {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode({
      'v': v,
      'type': type.name,
      'id': id,
      'from': from,
      'to': to,
      'ttl': ttl,
      'hop': hop,
      'ts': ts,
      'nonce': nonce,
      'ciphertext': ciphertext,
      'sig': sig,
    })));
    if (bytes.length > maxBytes) throw const MeshEnvelopeException('envelope too large');
    return bytes;
  }

  /// يرمي [MeshEnvelopeException] لأي بيانات مشوّهة (لا يرمي غيره).
  factory MeshEnvelope.fromBytes(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const MeshEnvelopeException('envelope too large');
    final Object? raw;
    try {
      raw = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const MeshEnvelopeException('not json');
    }
    if (raw is! Map<String, dynamic>) throw const MeshEnvelopeException('not an object');
    final Map<String, dynamic> obj = raw; // نسخة مُرقّاة: الإغلاقات أدناه لا تحتفظ بترقية raw

    String str(String k, {bool required = true}) {
      final x = obj[k];
      if (x is String && (x.isNotEmpty || !required)) return x;
      if (x == null && !required) return '';
      throw MeshEnvelopeException('bad field $k');
    }

    int integer(String k) {
      final x = obj[k];
      if (x is int) return x;
      throw MeshEnvelopeException('bad field $k');
    }

    final version = integer('v');
    if (version != currentVersion) throw const MeshEnvelopeException('unsupported version');
    final typeName = str('type');
    final type = MeshEnvelopeType.values.where((t) => t.name == typeName).firstOrNull;
    if (type == null) throw const MeshEnvelopeException('unknown type');

    final ttl = integer('ttl');
    final hop = integer('hop');
    if (ttl < 0 || ttl > 32 || hop < 0 || hop > 64) throw const MeshEnvelopeException('bad ttl/hop');

    final env = MeshEnvelope(
      v: version,
      type: type,
      id: str('id'),
      from: str('from'),
      to: str('to'),
      ts: integer('ts'),
      ttl: ttl,
      hop: hop,
      nonce: str('nonce', required: type == MeshEnvelopeType.msg),
      ciphertext: str('ciphertext', required: type == MeshEnvelopeType.msg),
      sig: str('sig'),
    );
    return env;
  }
}

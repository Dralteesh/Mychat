import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/mesh/mesh_envelope.dart';

MeshEnvelope sample() => MeshEnvelope.message(
      id: 'm1',
      from: 'a',
      to: 'b',
      at: DateTime.fromMillisecondsSinceEpoch(1000),
      nonce: 'n',
      ciphertext: 'c',
    ).withSig('s');

void main() {
  test('تحويل ذهابًا وإيابًا', () {
    final e = MeshEnvelope.fromBytes(sample().toBytes());
    expect(e.id, 'm1');
    expect(e.type, MeshEnvelopeType.msg);
    expect(e.ttl, 5);
    expect(e.sig, 's');
  });

  test('ACK يقبل nonce وciphertext فارغين', () {
    final ack = MeshEnvelope.ack(messageId: 'm1', from: 'b', to: 'a', at: DateTime.now()).withSig('s');
    expect(MeshEnvelope.fromBytes(ack.toBytes()).type, MeshEnvelopeType.ack);
  });

  test('forwarded ينقص ttl ويزيد hop ولا يغيّر التوقيع ولا بايتاته', () {
    final e = sample();
    final f = e.forwarded();
    expect(f.ttl, e.ttl - 1);
    expect(f.hop, 1);
    expect(f.sig, e.sig);
    expect(f.signingBytes(), e.signingBytes());
  });

  test('تغيير ciphertext يغيّر بايتات التوقيع', () {
    final e = sample();
    final t = MeshEnvelope(
      type: e.type, id: e.id, from: e.from, to: e.to, ts: e.ts, ttl: e.ttl,
      nonce: e.nonce, ciphertext: 'tampered', sig: e.sig,
    );
    expect(t.signingBytes(), isNot(e.signingBytes()));
  });

  test('dedupeKey يميّز الرسالة عن ACK لها', () {
    final m = sample();
    final a = MeshEnvelope.ack(messageId: 'm1', from: 'b', to: 'a', at: DateTime.now());
    expect(m.dedupeKey, isNot(a.dedupeKey));
  });

  test('بيانات تالفة ترمي MeshEnvelopeException فقط', () {
    Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
    for (final bad in [
      'not json',
      '[]',
      '{}',
      '{"v":2,"type":"msg","id":"x","from":"a","to":"b","ttl":1,"hop":0,"ts":1,"nonce":"n","ciphertext":"c","sig":"s"}',
      '{"v":1,"type":"zzz","id":"x","from":"a","to":"b","ttl":1,"hop":0,"ts":1,"nonce":"n","ciphertext":"c","sig":"s"}',
      '{"v":1,"type":"msg","id":"x","from":"a","to":"b","ttl":999,"hop":0,"ts":1,"nonce":"n","ciphertext":"c","sig":"s"}',
      '{"v":1,"type":"msg","id":"","from":"a","to":"b","ttl":1,"hop":0,"ts":1,"nonce":"n","ciphertext":"c","sig":"s"}',
    ]) {
      expect(() => MeshEnvelope.fromBytes(b(bad)), throwsA(isA<MeshEnvelopeException>()), reason: bad);
    }
  });

  test('الحجم الأكبر من الحد مرفوض', () {
    final big = MeshEnvelope.message(
      id: 'm', from: 'a', to: 'b', at: DateTime.now(), nonce: 'n', ciphertext: 'x' * MeshEnvelope.maxBytes,
    );
    expect(() => big.toBytes(), throwsA(isA<MeshEnvelopeException>()));
  });
}

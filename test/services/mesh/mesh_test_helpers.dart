import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:mychat/services/mesh/envelope_signer.dart';
import 'package:mychat/services/mesh/mesh_link.dart';

/// توقيع وهمي: "sig:<uid>:<hash بسيط>". يكشف التلاعب بالحقول الموقَّعة.
class FakeSigner implements EnvelopeSigner {
  FakeSigner(this.uid);
  final String uid;

  static String _digest(Uint8List d) => base64Encode(d).hashCode.toString();

  @override
  Future<String> sign(Uint8List data) async => 'sig:$uid:${_digest(data)}';

  @override
  Future<bool> verify({required String signerUid, required Uint8List data, required String signature}) async =>
      signature == 'sig:$signerUid:${_digest(data)}';
}

/// وصلة وهمية: تسجّل الإرسال، وقد تُربط بوصلة أخرى لمحاكاة شبكة.
class FakeLink implements MeshLink {
  final Set<String> peers = {};
  final List<({String to, Uint8List bytes})> sent = [];
  bool failSends = false;

  @override
  Set<String> get connectedPeerIds => peers;

  @override
  Future<bool> send(String peerId, Uint8List bytes) async {
    if (failSends || !peers.contains(peerId)) return false;
    sent.add((to: peerId, bytes: bytes));
    return true;
  }
}

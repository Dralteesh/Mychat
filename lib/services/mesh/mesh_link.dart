import 'dart:typed_data';

/// واجهة النقل كما يراها [MeshRouter]. الأقران يُعرَّفون بـuid.
/// التنفيذ الحقيقي: NearbyConnectionsLink (services/nearby).
abstract class MeshLink {
  /// الأقران المتصلون الآن.
  Set<String> get connectedPeerIds;

  /// يرسل بايتات لقرين متصل. يعيد false إن تعذّر (انقطع مثلًا). لا يرمي.
  Future<bool> send(String peerId, Uint8List bytes);
}

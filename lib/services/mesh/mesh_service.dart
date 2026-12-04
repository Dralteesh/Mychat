import 'dart:async';

import '../nearby/nearby_connections_link.dart';
import 'mesh_router.dart';

/// يربط [NearbyConnectionsLink] بـ[MeshRouter]. هذا هو كل ما يلزم لتشغيل الـMesh:
/// أنشئه، استدعِ [start]، وأرسل عبر `router.send`.
class MeshService {
  MeshService({required this.link, required this.router});

  final NearbyConnectionsLink link;
  final MeshRouter router;

  final _subs = <StreamSubscription<Object?>>[];

  Future<void> start() async {
    await router.cleanup();
    _subs
      ..add(link.incoming.listen((e) => router.handleIncoming(e.bytes, fromPeer: e.peerId)))
      ..add(link.peerConnected.listen(router.onPeerConnected));
    await link.start();
  }

  Future<void> stop() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await link.stop();
  }
}

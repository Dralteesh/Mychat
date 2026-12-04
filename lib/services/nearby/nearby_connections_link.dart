import 'dart:async';
import 'dart:typed_data';

import 'package:nearby_connections/nearby_connections.dart';

import '../../core/constants/mesh_constants.dart';
import '../mesh/mesh_link.dart';

/// نقل Nearby Connections (Android) خلف واجهة [MeshLink].
/// اسم القرين المُعلَن = uid. هو للتوجيه فقط؛ الأمان من توقيع الظروف لا من هذا الاسم.
///
/// لم يُجرَّب على جهاز بعد: يتطلب أذونات المرحلة 6 (انظر docs/mesh_protocol.md).
class NearbyConnectionsLink implements MeshLink {
  NearbyConnectionsLink({required this.myUid});

  final String myUid;
  final _nearby = Nearby();

  /// endpointId ← uid، للأقران المتصلين فعلًا.
  final Map<String, String> _connected = {};
  final Map<String, String> _discovered = {}; // endpointId ← uid
  final Set<String> _requested = {};

  final _incoming = StreamController<({String peerId, Uint8List bytes})>.broadcast();
  final _peers = StreamController<Set<String>>.broadcast();

  /// بايتات واردة مع uid القرين المرسل.
  Stream<({String peerId, Uint8List bytes})> get incoming => _incoming.stream;

  /// يبثّ مجموعة الأقران المتصلين عند كل تغيّر (يغذّي مزوّد حالة الاتصال).
  Stream<Set<String>> get peersChanged => _peers.stream;

  /// يبثّ uid القرين عند اتصاله (لاستدعاء MeshRouter.onPeerConnected).
  final _connectedEvents = StreamController<String>.broadcast();
  Stream<String> get peerConnected => _connectedEvents.stream;

  @override
  Set<String> get connectedPeerIds => _connected.values.toSet();

  Future<void> start() async {
    await _nearby.startAdvertising(
      myUid,
      Strategy.P2P_CLUSTER,
      serviceId: MeshConstants.serviceId,
      onConnectionInitiated: _onInitiated,
      onConnectionResult: _onResult,
      onDisconnected: _onDisconnected,
    );
    await _nearby.startDiscovery(
      myUid,
      Strategy.P2P_CLUSTER,
      serviceId: MeshConstants.serviceId,
      onEndpointFound: (id, name, serviceId) {
        _discovered[id] = name;
        _maybeRequest(id, name);
      },
      onEndpointLost: (id) {
        if (id != null) {
          _discovered.remove(id);
          _requested.remove(id);
        }
      },
    );
  }

  Future<void> stop() async {
    await _nearby.stopAdvertising();
    await _nearby.stopDiscovery();
    await _nearby.stopAllEndpoints();
    _connected.clear();
    _discovered.clear();
    _requested.clear();
    _peers.add(const {});
  }

  Future<void> dispose() async {
    await stop();
    await _incoming.close();
    await _peers.close();
    await _connectedEvents.close();
  }

  /// القرين صاحب الـuid الأصغر هو من يطلب الاتصال، لتفادي اتصالين متقاطعين.
  void _maybeRequest(String endpointId, String peerUid) {
    if (peerUid == myUid || _connected.containsValue(peerUid)) return;
    if (myUid.compareTo(peerUid) >= 0) return;
    if (!_requested.add(endpointId)) return;
    _nearby
        .requestConnection(
          myUid,
          endpointId,
          onConnectionInitiated: _onInitiated,
          onConnectionResult: _onResult,
          onDisconnected: _onDisconnected,
        )
        .catchError((_) {
      _requested.remove(endpointId);
      return false;
    });
  }

  final Map<String, String> _pendingNames = {};

  void _onInitiated(String endpointId, ConnectionInfo info) {
    _pendingNames[endpointId] = info.endpointName;
    _nearby.acceptConnection(
      endpointId,
      onPayLoadRecieved: (id, payload) {
        final bytes = payload.bytes;
        final peer = _connected[id];
        if (payload.type == PayloadType.BYTES && bytes != null && peer != null) {
          _incoming.add((peerId: peer, bytes: bytes));
        }
      },
    );
  }

  void _onResult(String endpointId, Status status) {
    final name = _pendingNames.remove(endpointId);
    _requested.remove(endpointId);
    if (status != Status.CONNECTED || name == null) return;
    _connected[endpointId] = name;
    _peers.add(connectedPeerIds);
    _connectedEvents.add(name);
  }

  void _onDisconnected(String endpointId) {
    _connected.remove(endpointId);
    _requested.remove(endpointId);
    _peers.add(connectedPeerIds);
  }

  @override
  Future<bool> send(String peerId, Uint8List bytes) async {
    final endpoint = _connected.entries.where((e) => e.value == peerId).map((e) => e.key).firstOrNull;
    if (endpoint == null) return false;
    try {
      await _nearby.sendBytesPayload(endpoint, bytes);
      return true;
    } catch (_) {
      return false;
    }
  }
}

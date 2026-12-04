import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/connection_status.dart';

/// عدد الأقران المتصلين قريبًا. يُحدَّث من NearbyTransport في المرحلة 6.
final nearbyPeersProvider = StateProvider<int>((ref) => 0);

final _networkProvider = StreamProvider<List<ConnectivityResult>>((ref) async* {
  final c = Connectivity();
  yield await c.checkConnectivity();
  yield* c.onConnectivityChanged;
});

final connectionStatusProvider = Provider<ConnectionStatus>((ref) {
  final results = ref.watch(_networkProvider).valueOrNull ?? const [ConnectivityResult.none];
  final peers = ref.watch(nearbyPeersProvider);
  return resolveConnectionStatus(results: results, nearbyPeers: peers);
});

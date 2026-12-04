import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/connection_status.dart';

void main() {
  test('شبكة متاحة = online حتى لو وُجد أقران', () {
    expect(resolveConnectionStatus(results: [ConnectivityResult.wifi], nearbyPeers: 2), ConnectionStatus.online);
  });
  test('بلا شبكة مع أقران = nearby', () {
    expect(resolveConnectionStatus(results: [ConnectivityResult.none], nearbyPeers: 1), ConnectionStatus.nearby);
  });
  test('بلا شبكة وبلا أقران = offline', () {
    expect(resolveConnectionStatus(results: [ConnectivityResult.none], nearbyPeers: 0), ConnectionStatus.offline);
  });
}

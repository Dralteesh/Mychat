import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/calls/ice_servers.dart';

void main() {
  const stun = 'stun:stun.l.google.com:19302';

  test('STUN فقط عندما لا يوجد TURN', () {
    expect(buildIceServers(stunUrl: stun), [
      {'urls': stun},
    ]);
  });

  test('TURN مكتمل يُضاف بعد STUN', () {
    final servers = buildIceServers(
      stunUrl: stun,
      turnUrl: 'turn:turn.mychat.app:3478',
      turnUsername: 'u',
      turnCredential: 'p',
    );
    expect(servers.length, 2);
    expect(servers[1], {'urls': 'turn:turn.mychat.app:3478', 'username': 'u', 'credential': 'p'});
  });

  test('TURN ناقص البيانات أو النموذجي يُتجاهل', () {
    expect(buildIceServers(stunUrl: stun, turnUrl: 'turn:x:3478', turnUsername: '', turnCredential: 'p').length, 1);
    expect(buildIceServers(stunUrl: stun, turnUrl: 'turn:x:3478', turnUsername: 'u').length, 1);
    expect(
      buildIceServers(stunUrl: stun, turnUrl: 'turn:turn.example.com:3478', turnUsername: 'u', turnCredential: 'p').length,
      1,
    );
  });

  test('STUN فارغ لا يُضاف', () {
    expect(buildIceServers(stunUrl: '  '), isEmpty);
  });
}

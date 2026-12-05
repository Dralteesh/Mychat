import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/settings/sign_out_service.dart';

void main() {
  test('يلغي تسجيل الجهاز قبل الخروج', () async {
    final log = <String>[];
    final s = SignOutService(
      unregisterDevice: () async => log.add('unregister'),
      signOut: () async => log.add('signOut'),
    );
    await s.signOut();
    expect(log, ['unregister', 'signOut']);
  });

  test('فشل إلغاء التسجيل لا يمنع الخروج', () async {
    final log = <String>[];
    final s = SignOutService(
      unregisterDevice: () async => throw Exception('network'),
      signOut: () async => log.add('signOut'),
    );
    await s.signOut();
    expect(log, ['signOut']);
  });

  test('فشل الخروج نفسه يصل للمستدعي', () async {
    final s = SignOutService(
      unregisterDevice: () async {},
      signOut: () async => throw Exception('auth'),
    );
    await expectLater(s.signOut(), throwsException);
  });
}

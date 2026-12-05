import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/settings/sign_out_service.dart';

void main() {
  wipeTests();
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

void wipeTests() {
  test('المسح يأتي بعد الخروج، ولا يحدث دون طلب', () async {
    final log = <String>[];
    SignOutService build() => SignOutService(
          unregisterDevice: () async => log.add('unregister'),
          signOut: () async => log.add('signOut'),
          wipeLocalData: () async => log.add('wipe'),
        );
    await build().signOut(wipe: true);
    expect(log, ['unregister', 'signOut', 'wipe']);
    log.clear();
    await build().signOut();
    expect(log, ['unregister', 'signOut']);
  });

  test('فشل الخروج لا يمسح البيانات', () async {
    final log = <String>[];
    final s = SignOutService(
      unregisterDevice: () async {},
      signOut: () async => throw Exception('auth'),
      wipeLocalData: () async => log.add('wipe'),
    );
    await expectLater(s.signOut(wipe: true), throwsException);
    expect(log, isEmpty);
  });
}

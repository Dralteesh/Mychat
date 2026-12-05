import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/privacy/local_data_wiper.dart';

void main() {
  test('تُنفَّذ كل الخطوات بالترتيب', () async {
    final log = <String>[];
    final w = LocalDataWiper(
      clearDatabase: () async => log.add('db'),
      clearKeys: () async => log.add('keys'),
      clearFiles: () async => log.add('files'),
      clearPrefs: () async => log.add('prefs'),
    );
    await w.wipe();
    expect(log, ['db', 'keys', 'files', 'prefs']);
  });

  test('فشل خطوة لا يمنع الباقي ويُبلَّغ بما فشل', () async {
    final log = <String>[];
    final w = LocalDataWiper(
      clearDatabase: () async => throw Exception('locked'),
      clearKeys: () async => log.add('keys'),
      clearFiles: () async => throw Exception('io'),
      clearPrefs: () async => log.add('prefs'),
    );
    await expectLater(
      w.wipe(),
      throwsA(isA<LocalWipeException>().having((e) => e.failedSteps, 'failedSteps', ['database', 'files'])),
    );
    expect(log, ['keys', 'prefs']);
  });
}

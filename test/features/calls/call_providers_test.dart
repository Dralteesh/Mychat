import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/calls/call_providers.dart';
import 'package:mychat/features/chats/chat_providers.dart';

import '../../services/calls/call_controller_test.dart' show FakeEngine, MemorySignaling;

void main() {
  ProviderContainer make({required bool withEngine}) {
    final c = ProviderContainer(overrides: [
      myUidProvider.overrideWithValue('me'),
      callSignalingGatewayProvider.overrideWithValue(MemorySignaling()),
      callEngineProvider.overrideWithValue(withEngine ? FakeEngine() : null),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  test('بلا محرّك وسائط لا متحكم (فلا مكالمات واردة ترنّ بلا جدوى)', () {
    expect(make(withEngine: false).read(callControllerProvider), isNull);
  });

  test('بلا مزامن جاهز (ملف غير مكتمل أو Firebase غير مهيّأ) لا متحكم', () {
    expect(make(withEngine: true).read(callControllerProvider), isNull);
  });
}

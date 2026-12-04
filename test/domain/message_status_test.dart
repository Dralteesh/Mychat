import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/message_status.dart';

void main() {
  test('الانتقالات المسموحة للأمام فقط', () {
    expect(MessageStatus.pending.canTransitionTo(MessageStatus.sent), isTrue);
    expect(MessageStatus.sent.canTransitionTo(MessageStatus.read), isTrue);
    expect(MessageStatus.read.canTransitionTo(MessageStatus.delivered), isFalse);
  });

  test('failed يعود إلى pending فقط', () {
    expect(MessageStatus.failed.canTransitionTo(MessageStatus.pending), isTrue);
    expect(MessageStatus.failed.canTransitionTo(MessageStatus.sent), isFalse);
    expect(MessageStatus.pending.canTransitionTo(MessageStatus.failed), isTrue);
    expect(MessageStatus.sent.canTransitionTo(MessageStatus.failed), isFalse);
  });
}

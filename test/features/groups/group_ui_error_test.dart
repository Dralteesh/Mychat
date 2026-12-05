import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/group_rules.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/features/groups/group_ui_error.dart';

void main() {
  test('كل رمز قواعد يُحوَّل لخطأ واجهة', () {
    for (final c in GroupErrorCode.values) {
      expect(groupUiErrorOf(GroupRuleException(c)), isA<GroupUiError>(), reason: c.name);
    }
    expect(groupUiErrorOf(const GroupRuleException(GroupErrorCode.tooFewMembers)), GroupUiError.tooFewMembers);
    expect(groupUiErrorOf(const GroupRuleException(GroupErrorCode.alreadyMember)), GroupUiError.alreadyAdded);
    expect(groupUiErrorOf(const GroupRuleException(GroupErrorCode.notAdmin)), GroupUiError.notAdmin);
  });

  test('رفض القواعد على الخادم = denied، وغيره = network', () {
    expect(groupUiErrorOf(const PermanentSendFailure('permission-denied')), GroupUiError.denied);
    expect(groupUiErrorOf(Exception('timeout')), GroupUiError.network);
  });
}

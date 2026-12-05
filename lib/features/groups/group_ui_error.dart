import '../../domain/group_rules.dart';
import '../../domain/repositories/remote_chat_gateway.dart';

/// أخطاء شاشات المجموعات (مجمَّعة: بحث الأعضاء + قواعد المجموعة + الشبكة).
enum GroupUiError {
  invalidPhone,
  userNotFound,
  self,
  alreadyAdded,
  invalidTitle,
  tooFewMembers,
  tooManyMembers,
  notAdmin,
  notMember,
  cannotRemoveSelf,
  groupNotFound,
  denied,
  network,
  unavailable,
}

/// يحوّل استثناء من [GroupService]/البوابة إلى خطأ للواجهة.
GroupUiError groupUiErrorOf(Object e) {
  if (e is GroupRuleException) {
    switch (e.code) {
      case GroupErrorCode.invalidTitle:
        return GroupUiError.invalidTitle;
      case GroupErrorCode.tooFewMembers:
        return GroupUiError.tooFewMembers;
      case GroupErrorCode.tooManyMembers:
        return GroupUiError.tooManyMembers;
      case GroupErrorCode.notAdmin:
        return GroupUiError.notAdmin;
      case GroupErrorCode.notMember:
        return GroupUiError.notMember;
      case GroupErrorCode.alreadyMember:
        return GroupUiError.alreadyAdded;
      case GroupErrorCode.cannotRemoveSelf:
        return GroupUiError.cannotRemoveSelf;
      case GroupErrorCode.notFound:
        return GroupUiError.groupNotFound;
    }
  }
  if (e is PermanentSendFailure) return GroupUiError.denied; // رفضته قواعد الأمان
  return GroupUiError.network;
}

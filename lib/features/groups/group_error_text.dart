import '../../l10n/gen/app_localizations.dart';
import 'group_ui_error.dart';

String groupErrorText(AppLocalizations l, GroupUiError e) {
  switch (e) {
    case GroupUiError.invalidPhone:
      return l.errInvalidPhone;
    case GroupUiError.userNotFound:
      return l.errUserNotFound;
    case GroupUiError.self:
      return l.errChatWithSelf;
    case GroupUiError.alreadyAdded:
      return l.errAlreadyAdded;
    case GroupUiError.invalidTitle:
      return l.errGroupTitle;
    case GroupUiError.tooFewMembers:
      return l.errGroupTooFew;
    case GroupUiError.tooManyMembers:
      return l.errGroupTooMany;
    case GroupUiError.notAdmin:
      return l.errGroupNotAdmin;
    case GroupUiError.notMember:
    case GroupUiError.groupNotFound:
      return l.errNotInGroup;
    case GroupUiError.cannotRemoveSelf:
      return l.errUnknown;
    case GroupUiError.denied:
      return l.errGroupDenied;
    case GroupUiError.network:
      return l.errNetwork;
    case GroupUiError.unavailable:
      return l.errUnavailable;
  }
}

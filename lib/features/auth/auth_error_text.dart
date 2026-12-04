import '../../domain/repositories/auth_gateway.dart';
import '../../l10n/gen/app_localizations.dart';

String authErrorText(AppLocalizations l, AuthFailureCode code) {
  switch (code) {
    case AuthFailureCode.invalidPhone:
      return l.errInvalidPhone;
    case AuthFailureCode.invalidCode:
      return l.errInvalidCode;
    case AuthFailureCode.codeExpired:
      return l.errCodeExpired;
    case AuthFailureCode.tooManyRequests:
      return l.errTooMany;
    case AuthFailureCode.network:
      return l.errNetwork;
    case AuthFailureCode.unavailable:
      return l.errUnavailable;
    case AuthFailureCode.unknown:
      return l.errUnknown;
  }
}

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// وصول موحّد لمتغيرات البيئة. المفاتيح من .env أو Remote Config، لا من الكود.
class Env {
  const Env._();

  static Future<void> load() => dotenv.load(fileName: '.env', isOptional: true);

  static String get stunUrl => dotenv.maybeGet('STUN_URL') ?? 'stun:stun.l.google.com:19302';
  static String? get turnUrl => dotenv.maybeGet('TURN_URL');
  static String? get turnUsername => dotenv.maybeGet('TURN_USERNAME');
  static String? get turnCredential => dotenv.maybeGet('TURN_CREDENTIAL');
}

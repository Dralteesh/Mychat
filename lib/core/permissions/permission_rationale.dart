import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_tokens.dart';
import '../widgets/app_button.dart';

/// أنواع الأذونات التي نشرحها قبل طلبها.
enum RationaleKind { microphone, camera, location, notifications, nearby }

class RationaleText {
  const RationaleText({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;
}

/// نص الشرح لكل إذن (عربي/إنجليزي). لماذا نحتاجه وماذا نفعل به، بلا مصطلحات تقنية.
RationaleText rationaleFor(RationaleKind kind, String languageCode) {
  final ar = languageCode == 'ar';
  switch (kind) {
    case RationaleKind.microphone:
      return RationaleText(
        icon: Icons.mic_none,
        title: ar ? 'نحتاج الميكروفون' : 'Microphone access',
        body: ar
            ? 'لتسجيل الرسائل الصوتية وإجراء المكالمات. لا نسجّل شيئًا إلا حين تطلب أنت.'
            : 'To record voice messages and make calls. Nothing is recorded unless you start it.',
      );
    case RationaleKind.camera:
      return RationaleText(
        icon: Icons.photo_camera_outlined,
        title: ar ? 'نحتاج الكاميرا' : 'Camera access',
        body: ar
            ? 'لالتقاط الصور وإجراء مكالمات الفيديو. الصور تُشفَّر قبل إرسالها.'
            : 'To take photos and make video calls. Photos are encrypted before they are sent.',
      );
    case RationaleKind.location:
      return RationaleText(
        icon: Icons.location_on_outlined,
        title: ar ? 'نحتاج موقعك' : 'Location access',
        body: ar
            ? 'لإرسال موقعك الحالي في المحادثة عندما تختار ذلك فقط.'
            : 'To share your current location in a chat, only when you choose to.',
      );
    case RationaleKind.notifications:
      return RationaleText(
        icon: Icons.notifications_none,
        title: ar ? 'السماح بالإشعارات' : 'Allow notifications',
        body: ar
            ? 'لتنبيهك بالرسائل والمكالمات الواردة حتى والتطبيق مغلق.'
            : 'To alert you to new messages and calls even when the app is closed.',
      );
    case RationaleKind.nearby:
      return RationaleText(
        icon: Icons.wifi_tethering,
        title: ar ? 'الاتصال بالأجهزة القريبة' : 'Nearby devices',
        body: ar
            ? 'لتتراسل مع من حولك دون إنترنت عبر البلوتوث وWi-Fi. يطلب النظام أذونات البلوتوث والأجهزة القريبة (وقد يطلب الموقع في بعض الأجهزة) ولا نستخدم موقعك لغير ذلك.'
            : 'To message people around you without internet over Bluetooth and Wi-Fi. Android asks for Bluetooth and nearby-devices access (and location on some devices); we use it for nothing else.',
      );
  }
}

class RationaleStrings {
  const RationaleStrings._(this.ar);
  factory RationaleStrings.of(String languageCode) => RationaleStrings._(languageCode == 'ar');
  final bool ar;

  String get proceed => ar ? 'متابعة' : 'Continue';
  String get notNow => ar ? 'ليس الآن' : 'Not now';
  String get openSettings => ar ? 'فتح الإعدادات' : 'Open settings';
  String get deniedTitle => ar ? 'الإذن مرفوض' : 'Permission denied';
  String get deniedBody => ar
      ? 'لم يعد النظام يعرض طلب الإذن. فعّله من إعدادات التطبيق لتتمكن من المتابعة.'
      : 'The system will no longer show the request. Enable it in the app settings to continue.';
}

/// يحفظ أي أذونات شُرحت من قبل حتى لا نكرر الشرح في كل مرة.
abstract class RationaleSeenStore {
  bool isSeen(RationaleKind kind);
  Future<void> markSeen(RationaleKind kind);
}

class PrefsRationaleSeenStore implements RationaleSeenStore {
  PrefsRationaleSeenStore(this._prefs);
  final SharedPreferences _prefs;

  static String _key(RationaleKind k) => 'permission_rationale_seen_${k.name}';

  @override
  bool isSeen(RationaleKind kind) => _prefs.getBool(_key(kind)) ?? false;

  @override
  Future<void> markSeen(RationaleKind kind) => _prefs.setBool(_key(kind), true);
}

/// يشرح الإذن قبل طلب النظام له. يعيد true للمتابعة (وطلب الإذن من المستدعي)،
/// وfalse إن اختار المستخدم «ليس الآن». يُعرض الشرح مرة واحدة فقط لكل إذن، ثم يعيد true مباشرة.
Future<bool> confirmRationale(
  BuildContext context,
  RationaleKind kind,
  RationaleSeenStore store,
) async {
  if (store.isSeen(kind)) return true;
  final lang = Localizations.localeOf(context).languageCode;
  final text = rationaleFor(kind, lang);
  final s = RationaleStrings.of(lang);
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(text.icon, size: 32),
      title: Text(text.title, textAlign: TextAlign.center),
      content: Text(text.body),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsPadding: const EdgeInsets.fromLTRB(Gaps.lg, 0, Gaps.lg, Gaps.md),
      actions: [
        AppButton(label: s.notNow, kind: AppButtonKind.text, onPressed: () => Navigator.of(ctx).pop(false)),
        AppButton(label: s.proceed, onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    ),
  );
  if (go != true) return false;
  await store.markSeen(kind);
  return true;
}

/// عندما يُرفض الإذن نهائيًا: يعرض شرحًا ويعيد true إن أراد المستخدم فتح الإعدادات
/// (المستدعي ينفّذ `openAppSettings()`).
Future<bool> confirmOpenSettings(BuildContext context, RationaleKind kind) async {
  final lang = Localizations.localeOf(context).languageCode;
  final text = rationaleFor(kind, lang);
  final s = RationaleStrings.of(lang);
  final open = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(text.icon, size: 32),
      title: Text(s.deniedTitle, textAlign: TextAlign.center),
      content: Text('${text.body}\n\n${s.deniedBody}'),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsPadding: const EdgeInsets.fromLTRB(Gaps.lg, 0, Gaps.lg, Gaps.md),
      actions: [
        AppButton(label: s.notNow, kind: AppButtonKind.text, onPressed: () => Navigator.of(ctx).pop(false)),
        AppButton(label: s.openSettings, onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    ),
  );
  return open ?? false;
}

/// شروح المكالمة قبل بدئها: الميكروفون دائمًا، والكاميرا إضافةً لمكالمة الفيديو.
/// يعيد false إن رفض المستخدم أيًّا منها («ليس الآن»).
Future<bool> confirmCallRationales(BuildContext context, RationaleSeenStore store, {required bool video}) async {
  if (!await confirmRationale(context, RationaleKind.microphone, store)) return false;
  if (!video) return true;
  if (!context.mounted) return false;
  return confirmRationale(context, RationaleKind.camera, store);
}

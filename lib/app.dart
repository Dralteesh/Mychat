import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/calls/call_providers.dart';
import 'features/chats/chat_providers.dart';
import 'features/identity/sign_key_providers.dart';
import 'features/mesh/mesh_providers.dart';
import 'features/push/push_banner_host.dart';
import 'features/push/push_providers.dart';
import 'features/settings/settings_controller.dart';
import 'l10n/gen/app_localizations.dart';

class MyChatApp extends ConsumerWidget {
  const MyChatApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(syncServiceProvider); // المزامن حيّ طوال عمر التطبيق
    ref.watch(deviceRegistrationProvider); // تسجيل رمز الإشعارات للجهاز
    ref.watch(pushNotificationServiceProvider); // استقبال الإشعارات وفتح المحادثة
    ref.watch(muteServiceProvider); // مزامنة كتم المحادثات
    ref.watch(signKeyPublisherProvider); // نشر مفتاح التحقق من التوقيع (Mesh)
    ref.watch(meshAutoStartProvider); // تشغيل الاتصال القريب (أندرويد)
    ref.watch(callRuntimeProvider); // استقبال المكالمات وفتح شاشتها (يتطلب محرّك الوسائط)
    final settings = ref.watch(settingsProvider);
    return MaterialApp.router(
      onGenerateTitle: (c) => AppLocalizations.of(c).appName,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => PushBannerHost(child: child ?? const SizedBox.shrink()),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      locale: settings.locale, // null = لغة النظام؛ RTL تلقائي مع العربية
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

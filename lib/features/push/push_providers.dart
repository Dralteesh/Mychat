import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/providers.dart';
import '../../core/router/app_router.dart';
import '../../core/router/routes.dart';
import '../../data/remote/firestore_device_gateway.dart';
import '../../data/remote/firestore_mute_gateway.dart';
import '../../domain/entities/connection_status.dart';
import '../../domain/repositories/device_gateway.dart';
import '../../domain/repositories/mute_gateway.dart';
import '../../services/push/device_registration_service.dart';
import '../../services/push/fcm_event_source.dart';
import '../../services/push/fcm_token_source.dart';
import '../../services/push/mute_service.dart';
import '../../services/push/push_event_source.dart';
import '../../services/push/push_notification_service.dart';
import '../../services/push/push_token_source.dart';
import '../chats/chat_providers.dart' show chatLocalStoreProvider, myUidProvider, syncEngineProvider;
import '../connectivity/connection_status_provider.dart';
import '../profile/profile_done_controller.dart';

final deviceGatewayProvider = Provider<DeviceGateway>((ref) {
  if (!ref.watch(firebaseReadyProvider)) throw StateError('Firebase غير مهيّأ');
  return FirestoreDeviceGateway();
});

final pushTokenSourceProvider = Provider<PushTokenSource>((ref) => FcmTokenSource());

class PrefsDeviceIdStore implements DeviceIdStore {
  PrefsDeviceIdStore(this._prefs);

  static const key = 'device_id';
  final SharedPreferences _prefs;

  @override
  String? read() => _prefs.getString(key);

  @override
  Future<void> write(String id) => _prefs.setString(key, id);
}

/// يسجّل جهاز المستخدم للإشعارات الدفعية. يعمل فقط لمستخدم مسجّل أكمل ملفه (مثل المزامن).
final deviceRegistrationProvider = Provider<DeviceRegistrationService?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final uid = ref.watch(myUidProvider);
  if (uid == null) return null;
  if (!ref.watch(profileDoneProvider.select((s) => s.contains(uid)))) return null;

  final service = DeviceRegistrationService(
    uid: uid,
    tokens: ref.watch(pushTokenSourceProvider),
    gateway: ref.watch(deviceGatewayProvider),
    ids: PrefsDeviceIdStore(ref.watch(sharedPrefsProvider)),
    platform: Platform.isIOS ? 'ios' : 'android',
    newId: () => const Uuid().v4(),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  // عند عودة الإنترنت نعيد كتابة رمز لم ينجح تسجيله.
  ref.listen<ConnectionStatus>(connectionStatusProvider, (prev, next) {
    if (next == ConnectionStatus.online && prev != ConnectionStatus.online) {
      unawaited(service.retryPending());
    }
  });
  unawaited(service.start());
  return service;
});

final pushEventSourceProvider = Provider<PushEventSource>((ref) => FcmEventSource());

/// آخر إشعار داخلي (والتطبيق مفتوح)، يعرضه PushBannerHost.
final pushNoticeProvider = StateProvider<PushNotice?>((ref) => null);

/// يفتح محادثة (من الشريط الداخلي أو من الضغط على إشعار النظام).
/// لا يفعل شيئًا إن كانت مفتوحة أصلًا، وينتظر إطارًا حتى يكون الموجّه جاهزًا (بدء من تطبيق مغلق).
final pushOpenConversationProvider = Provider<void Function(String conversationId)>((ref) {
  return (id) {
    if (ref.read(syncEngineProvider)?.activeConversationId == id) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(routerProvider).push(Routes.chatOf(id));
    });
  };
});

/// يربط الإشعارات الواردة بالتطبيق. يعمل لمستخدم مسجّل أكمل ملفه (مثل المزامن).
final pushNotificationServiceProvider = Provider<PushNotificationService?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final uid = ref.watch(myUidProvider);
  if (uid == null) return null;
  if (!ref.watch(profileDoneProvider.select((s) => s.contains(uid)))) return null;

  final service = PushNotificationService(
    events: ref.watch(pushEventSourceProvider),
    isActiveConversation: (id) => ref.read(syncEngineProvider)?.activeConversationId == id,
    onNotice: (n) => ref.read(pushNoticeProvider.notifier).state = n,
    onOpen: ref.read(pushOpenConversationProvider),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  unawaited(service.start());
  return service;
});

final muteGatewayProvider = Provider<MuteGateway>((ref) {
  if (!ref.watch(firebaseReadyProvider)) throw StateError('Firebase غير مهيّأ');
  return FirestoreMuteGateway();
});

/// كتم المحادثات: يزامن حالة الكتم من السحابة إلى القاعدة المحلية، ويكتب الكتم/إلغاءه.
final muteServiceProvider = Provider<MuteService?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final uid = ref.watch(myUidProvider);
  if (uid == null) return null;
  if (!ref.watch(profileDoneProvider.select((s) => s.contains(uid)))) return null;

  final service = MuteService(
    uid: uid,
    gateway: ref.watch(muteGatewayProvider),
    store: ref.watch(chatLocalStoreProvider),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  service.start();
  return service;
});

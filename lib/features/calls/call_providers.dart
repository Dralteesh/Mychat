import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/providers.dart';
import '../../core/router/app_router.dart';
import '../../core/router/routes.dart';
import '../../data/remote/firestore_call_signaling_gateway.dart';
import '../../domain/repositories/call_signaling_gateway.dart';
import '../../services/calls/call_controller.dart';
import '../../services/calls/call_engine.dart';
import '../../services/calls/call_video_source.dart';
import '../../services/calls/call_log_service.dart';
import '../../services/calls/call_state_machine.dart';
import '../../services/calls/ice_servers.dart';
import '../../services/calls/webrtc_call_engine.dart';
import '../chats/chat_providers.dart';

/// محرّك الوسائط (WebRTC صوتي) على أندرويد وiOS فقط؛ null في غيرهما فلا تُستقبل مكالمات
/// ولا تُبدأ، كي لا يرنّ الهاتف لمكالمة لا يمكن الرد عليها.
final callEngineProvider = Provider<CallEngine?>((ref) {
  final mobile = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
  if (!mobile) return null;
  final engine = WebRtcCallEngine(
    iceServers: buildIceServers(
      stunUrl: Env.stunUrl,
      turnUrl: Env.turnUrl,
      turnUsername: Env.turnUsername,
      turnCredential: Env.turnCredential,
    ),
  );
  ref.onDispose(() => unawaited(engine.close()));
  return engine;
});

/// مصدر الفيديو (نفس المحرّك) إن كان يدعمه.
final callVideoSourceProvider = Provider<CallVideoSource?>((ref) {
  final engine = ref.watch(callEngineProvider);
  if (engine is CallVideoSource) return engine as CallVideoSource; // ignore: unnecessary_cast
  return null;
});

/// يتجدد عند تغيّر مجاري الفيديو أو حالة الكاميرا، لتُعاد بناء شاشة المكالمة.
final callVideoChangesProvider = StreamProvider.autoDispose<void>((ref) async* {
  final source = ref.watch(callVideoSourceProvider);
  if (source == null) return;
  yield* source.streamsChanged;
});

final callSignalingGatewayProvider = Provider<CallSignalingGateway?>(
  (ref) => ref.watch(firebaseReadyProvider) ? FirestoreCallSignalingGateway() : null,
);

/// متحكم المكالمة الحالية. null إن غاب المحرّك أو التشوير أو لم يكتمل الملف الشخصي.
final callControllerProvider = Provider<CallController?>((ref) {
  final uid = ref.watch(myUidProvider);
  final gateway = ref.watch(callSignalingGatewayProvider);
  final engine = ref.watch(callEngineProvider);
  if (uid == null || gateway == null || engine == null) return null;
  if (ref.watch(syncEngineProvider) == null) return null;

  final controller = CallController(myUid: uid, gateway: gateway, engine: engine);
  ref.onDispose(() => unawaited(controller.dispose()));
  return controller;
});

final callSnapshotProvider = StreamProvider.autoDispose<CallSnapshot>((ref) async* {
  final controller = ref.watch(callControllerProvider);
  if (controller == null) return;
  yield controller.snapshot;
  yield* controller.snapshots;
});

/// يستمع للمكالمات الواردة ويفتح شاشة المكالمة عند بدء أي مكالمة (صادرة أو واردة).
final callRuntimeProvider = Provider<void>((ref) {
  final controller = ref.watch(callControllerProvider);
  final gateway = ref.watch(callSignalingGatewayProvider);
  final uid = ref.watch(myUidProvider);
  if (controller == null || gateway == null || uid == null) return;

  final incoming = gateway.incomingCalls(uid).listen(controller.onIncoming, onError: (_) {});
  final log = CallLogService(myUid: uid, store: ref.watch(chatLocalStoreProvider));
  var previous = controller.snapshot.phase;
  final phases = controller.snapshots.listen((s) {
    unawaited(log.onSnapshot(s)); // سجل المكالمة في المحادثة عند انتهائها
    final started = previous == CallPhase.idle && s.phase != CallPhase.idle && s.phase != CallPhase.ended;
    previous = s.phase;
    if (started) ref.read(routerProvider).push(Routes.call);
  });
  ref.onDispose(() {
    incoming.cancel();
    phases.cancel();
  });
});

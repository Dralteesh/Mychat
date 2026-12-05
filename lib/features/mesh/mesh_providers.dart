import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../services/mesh/mesh_router.dart';
import '../../services/mesh/mesh_runtime.dart';
import '../../services/mesh/mesh_service.dart';
import '../../services/nearby/nearby_connections_link.dart';
import '../chats/chat_providers.dart' show myUidProvider, syncEngineProvider;
import '../connectivity/connection_status_provider.dart' show nearbyPeersProvider;
import '../identity/sign_key_providers.dart';
import '../profile/profile_done_controller.dart';
import 'foreground_keep_alive.dart';
import 'mesh_permissions.dart';

/// وصلة Nearby لهذا المستخدم (Android). لا تبدأ العمل قبل `MeshService.start`.
final nearbyLinkProvider = Provider<NearbyConnectionsLink?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final uid = ref.watch(myUidProvider);
  if (uid == null) return null;
  if (!ref.watch(profileDoneProvider.select((s) => s.contains(uid)))) return null;
  final link = NearbyConnectionsLink(myUid: uid);
  ref.onDispose(() => link.dispose());
  return link;
});

/// موجّه الـMesh. الاستدعاءات نحو المزامن كسولة (`ref.read` داخل الدوال) لتفادي دورة اعتماد:
/// المزامن يرسل عبر الموجّه، والموجّه يسلّم الوارد للمزامن.
final Provider<MeshRouter?> meshRouterProvider = Provider<MeshRouter?>((ref) {
  final uid = ref.watch(myUidProvider);
  final link = ref.watch(nearbyLinkProvider);
  if (uid == null || link == null) return null;
  return MeshRouter(
    myUid: uid,
    store: ref.watch(meshStoreProvider),
    link: link,
    signer: ref.watch(envelopeSignerProvider),
    onMessageForMe: (env) async => await ref.read(syncEngineProvider)?.handleMeshMessage(env) ?? false,
    onAck: (id) => ref.read(syncEngineProvider)?.onMeshAck(id),
  );
});

/// يربط الوصلة بالموجّه.
final meshServiceProvider = Provider<MeshService?>((ref) {
  final link = ref.watch(nearbyLinkProvider);
  final router = ref.watch(meshRouterProvider);
  if (link == null || router == null) return null;
  final service = MeshService(link: link, router: router);
  ref.onDispose(() => service.stop());
  return service;
});

final meshKeepAliveProvider = Provider<MeshKeepAlive>((ref) => ForegroundTaskKeepAlive());

final meshPermissionsProvider = Provider<MeshPermissions>((ref) => PermissionHandlerMeshPermissions());

/// حالة تشغيل الـMesh (للواجهة).
final meshRuntimeStateProvider = StateProvider<MeshRuntimeState>((ref) => MeshRuntimeState.stopped);

/// مدير تشغيل الـMesh. null خارج أندرويد (Nearby لا تدعم iOS) أو قبل جاهزية الهوية.
final meshRuntimeProvider = Provider<MeshRuntime?>((ref) {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  final service = ref.watch(meshServiceProvider);
  final link = ref.watch(nearbyLinkProvider);
  if (service == null || link == null) return null;
  final runtime = MeshRuntime(
    permissions: ref.watch(meshPermissionsProvider),
    keepAlive: ref.watch(meshKeepAliveProvider),
    startService: service.start,
    stopService: service.stop,
    peers: link.peersChanged,
    onPeerCount: (n) => ref.read(nearbyPeersProvider.notifier).state = n,
    onState: (s) => ref.read(meshRuntimeStateProvider.notifier).state = s,
  );
  ref.onDispose(() => unawaited(runtime.dispose()));
  return runtime;
});

/// يشغّل الـMesh تلقائيًا بعد اكتمال الملف الشخصي (يُشاهَد من app.dart).
/// التأجيل ضروري: البدء يغيّر مزوّدات أخرى ولا يجوز ذلك أثناء بناء مزوّد.
final meshAutoStartProvider = Provider<void>((ref) {
  final runtime = ref.watch(meshRuntimeProvider);
  if (runtime != null) scheduleMicrotask(() => unawaited(runtime.start()));
});

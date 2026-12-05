import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/local/drift_chat_local_store.dart';
import '../../data/remote/firebase_blob_storage.dart';
import '../../data/remote/firestore_chat_gateway.dart';
import '../../data/remote/firestore_paths.dart';
import '../../data/remote/firestore_user_directory.dart';
import '../../domain/entities/connection_status.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/chat_local_store.dart';
import '../../domain/repositories/remote_chat_gateway.dart';
import '../../domain/repositories/user_directory.dart';
import '../../services/crypto/group_message_cipher.dart';
import '../../services/crypto/message_cipher.dart';
import '../../services/crypto/sodium_message_cipher.dart';
import '../../services/media/attachment_uploader.dart';
import '../../services/media/blob_storage.dart';
import '../../services/media/file_cipher.dart';
import '../../services/media/local_files.dart';
import '../../services/media/media_downloader.dart';
import '../../services/media/sodium_file_cipher.dart';
import '../../services/sync/chat_service.dart';
import '../../services/sync/peer_resolver.dart';
import '../../services/sync/sync_engine.dart';
import '../connectivity/connection_status_provider.dart';
import '../mesh/mesh_providers.dart' show meshRouterProvider;
import '../profile/profile_done_controller.dart';

final myUidProvider = Provider<String?>((ref) => ref.watch(authUidProvider).valueOrNull);

final chatLocalStoreProvider = Provider<ChatLocalStore>((ref) => DriftChatLocalStore(ref.watch(databaseProvider)));

final remoteChatGatewayProvider = Provider<RemoteChatGateway>((ref) {
  if (!ref.watch(firebaseReadyProvider)) throw StateError('Firebase غير مهيّأ');
  return FirestoreChatGateway();
});

final userDirectoryProvider = Provider<UserDirectory>((ref) {
  if (!ref.watch(firebaseReadyProvider)) throw StateError('Firebase غير مهيّأ');
  return FirestoreUserDirectory();
});

final messageCipherProvider = Provider<MessageCipher>((ref) => SodiumMessageCipher(ref.watch(identityKeyServiceProvider)));

final blobStorageProvider = Provider<BlobStorage>((ref) {
  if (!ref.watch(firebaseReadyProvider)) throw StateError('Firebase غير مهيّأ');
  return FirebaseBlobStorage();
});

final fileCipherProvider = Provider<FileCipher>((ref) => SodiumFileCipher());

final groupMessageCipherProvider = Provider<GroupMessageCipher>(
  (ref) => GroupMessageCipher(envelopes: ref.watch(messageCipherProvider), body: ref.watch(fileCipherProvider)),
);

final localFilesProvider = Provider<LocalFiles>((ref) => IoLocalFiles());

/// تنزيل المرفقات الواردة عند الحاجة (null دون Firebase).
final mediaDownloaderProvider = Provider<MediaDownloader?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return MediaDownloader(
    store: ref.watch(chatLocalStoreProvider),
    blobs: ref.watch(blobStorageProvider),
    cipher: ref.watch(fileCipherProvider),
    files: ref.watch(localFilesProvider),
  );
});

/// المزامن يعمل فقط لمستخدم مسجّل أكمل ملفه (أي أن مفاتيحه جاهزة).
final Provider<SyncEngine?> syncEngineProvider = Provider<SyncEngine?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  final uid = ref.watch(myUidProvider);
  if (uid == null) return null;
  if (!ref.watch(profileDoneProvider.select((s) => s.contains(uid)))) return null;

  final store = ref.watch(chatLocalStoreProvider);
  final engine = SyncEngine(
    myUid: uid,
    store: store,
    remote: ref.watch(remoteChatGatewayProvider),
    peers: PeerResolver(store, ref.watch(userDirectoryProvider)),
    cipher: ref.watch(messageCipherProvider),
    groupCipher: ref.watch(groupMessageCipherProvider),
    // كسول: الموجّه يعتمد على المزامن أيضًا (انظر mesh_providers.dart)، فلا نراقبه هنا.
    meshSend: (env) async {
      final router = ref.read(meshRouterProvider);
      if (router == null) throw StateError('الـMesh غير متاح');
      return router.send(env);
    },
    isOnline: () => ref.read(connectionStatusProvider) == ConnectionStatus.online,
    uploader: AttachmentUploader(
      cipher: ref.watch(fileCipherProvider),
      blobs: ref.watch(blobStorageProvider),
      files: ref.watch(localFilesProvider),
      pathFor: FirestorePaths.attachment,
    ),
  )..start();
  ref.onDispose(engine.dispose);
  return engine;
});

final chatServiceProvider = Provider<ChatService?>((ref) {
  final uid = ref.watch(myUidProvider);
  final engine = ref.watch(syncEngineProvider);
  if (uid == null || engine == null) return null;
  return ChatService(
    myUid: uid,
    store: ref.watch(chatLocalStoreProvider),
    engine: engine,
    files: ref.watch(localFilesProvider),
  );
});

/// يُبقي المزامن حيًا ويُعيد تفريغ الصندوق عند عودة الاتصال وكل 30 ثانية.
final syncServiceProvider = Provider<void>((ref) {
  final engine = ref.watch(syncEngineProvider);
  if (engine == null) return;

  ref.listen<ConnectionStatus>(connectionStatusProvider, (_, next) {
    if (next == ConnectionStatus.online) unawaited(engine.flushOutbox());
  });
  final timer = Timer.periodic(const Duration(seconds: 30), (_) {
    if (ref.read(connectionStatusProvider) == ConnectionStatus.online) unawaited(engine.flushOutbox());
  });
  ref.onDispose(timer.cancel);
});

/// المحادثات التي فيها رسائل فقط (الفارغة بعد فتحها لا تظهر).
final conversationsProvider = StreamProvider<List<Conversation>>((ref) {
  return ref
      .watch(chatLocalStoreProvider)
      .watchConversations()
      .map((l) => l.where((c) => c.lastMessage != null).toList());
});

/// سجل المكالمات (كل المحادثات الفردية)، الأحدث أولًا.
final callLogsProvider = StreamProvider.autoDispose<List<Message>>(
  (ref) => ref.watch(chatLocalStoreProvider).watchCallLogs(),
);

final conversationProvider = FutureProvider.autoDispose.family<Conversation?, String>(
  (ref, id) => ref.watch(chatLocalStoreProvider).getConversation(id),
);

final messagesProvider = StreamProvider.autoDispose.family<List<Message>, String>(
  (ref, conversationId) => ref.watch(chatLocalStoreProvider).watchMessages(conversationId),
);

final userProvider = StreamProvider.autoDispose.family<AppUser?, String>(
  (ref, uid) => ref.watch(chatLocalStoreProvider).watchUser(uid),
);

/// محادثة واحدة تتحدّث مباشرة (عنوان المجموعة وأعضاؤها يتغيّرون من الآخرين).
final conversationLiveProvider = StreamProvider.autoDispose.family<Conversation?, String>((ref, id) {
  return ref.watch(chatLocalStoreProvider).watchConversations().map((list) {
    for (final c in list) {
      if (c.id == id) return c;
    }
    return null;
  });
});

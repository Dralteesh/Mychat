import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/remote/firestore_group_gateway.dart';
import '../../domain/repositories/group_gateway.dart';
import '../../services/groups/group_service.dart';
import '../chats/chat_providers.dart';
import 'member_lookup.dart';

final groupGatewayProvider = Provider<GroupGateway>((ref) {
  if (!ref.watch(firebaseReadyProvider)) throw StateError('Firebase غير مهيّأ');
  return FirestoreGroupGateway();
});

/// null قبل جاهزية الحساب (لا Firebase أو لم يكتمل الملف): الأزرار تُظهر "غير متاح".
final groupServiceProvider = Provider<GroupService?>((ref) {
  final uid = ref.watch(myUidProvider);
  if (uid == null || ref.watch(syncEngineProvider) == null) return null;
  return GroupService(
    myUid: uid,
    store: ref.watch(chatLocalStoreProvider),
    gateway: ref.watch(groupGatewayProvider),
  );
});

final memberLookupProvider = Provider<MemberLookup?>((ref) {
  final uid = ref.watch(myUidProvider);
  if (uid == null || ref.watch(syncEngineProvider) == null) return null;
  final store = ref.watch(chatLocalStoreProvider);
  return MemberLookup(directory: ref.watch(userDirectoryProvider), myUid: uid, cacheUser: store.upsertUser);
});

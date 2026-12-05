import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/remote/firestore_profile_repository.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/profile_repository.dart';
import '../chats/chat_providers.dart';

final profileEditGatewayProvider = Provider<ProfileEditGateway>((ref) {
  if (!ref.watch(firebaseReadyProvider)) throw StateError('Firebase غير مهيّأ: لا يمكن تعديل الملف الشخصي.');
  return FirestoreProfileRepository();
});

/// ملفي من النسخة المحلية (تتحدّث مباشرة). null إن لم تُخزَّن بعد أو لا حساب.
final myProfileProvider = Provider.autoDispose<AsyncValue<AppUser?>>((ref) {
  final uid = ref.watch(myUidProvider);
  if (uid == null) return const AsyncData(null);
  return ref.watch(userProvider(uid));
});

/// حسابات سابقة لم تُخزَّن ملفاتها محليًا (الإعداد الأول لا يخزّنها): نجلبها مرة ونخزّنها بصمت.
final myProfileWarmupProvider = FutureProvider.autoDispose<void>((ref) async {
  if (!ref.watch(firebaseReadyProvider)) return;
  final uid = ref.watch(myUidProvider);
  if (uid == null) return;
  final store = ref.read(chatLocalStoreProvider);
  try {
    if (await store.getUser(uid) != null) return;
    final remote = await ref.read(profileRepositoryProvider).fetch(uid);
    if (remote != null) await store.upsertUser(remote);
  } catch (_) {/* دون اتصال: يظهر رقم الهاتف بدل الاسم */}
});

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/local/drift_draft_store.dart';
import '../../domain/repositories/draft_store.dart';

final draftStoreProvider = Provider<DraftStore>((ref) => DriftDraftStore(ref.watch(databaseProvider)));

/// كل المسودات للعرض في قائمة المحادثات.
final draftsProvider = StreamProvider<Map<String, String>>((ref) => ref.watch(draftStoreProvider).watchAll());

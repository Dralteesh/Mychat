import 'package:drift/drift.dart';

import '../../domain/repositories/draft_store.dart';
import 'database.dart';

/// يخزّن المسودات في جدول `drafts` (SQLite/SQLCipher مع بقية البيانات).
class DriftDraftStore implements DraftStore {
  DriftDraftStore(this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  @override
  Future<String?> load(String conversationId) async {
    final row = await (_db.select(_db.draftsTable)..where((t) => t.conversationId.equals(conversationId))).getSingleOrNull();
    return row?.text_;
  }

  @override
  Future<void> save(String conversationId, String text) async {
    if (text.trim().isEmpty) {
      await (_db.delete(_db.draftsTable)..where((t) => t.conversationId.equals(conversationId))).go();
      return;
    }
    await _db.into(_db.draftsTable).insertOnConflictUpdate(
          DraftsTableCompanion.insert(
            conversationId: conversationId,
            text_: text,
            updatedAt: _clock().millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Stream<Map<String, String>> watchAll() {
    return _db.select(_db.draftsTable).watch().map((rows) => {
          for (final r in rows)
            if (r.text_.trim().isNotEmpty) r.conversationId: r.text_,
        });
  }
}

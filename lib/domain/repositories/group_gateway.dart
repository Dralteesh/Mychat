import '../group_rules.dart';

/// مزامنة بيانات المجموعة (العنوان، الأعضاء، المشرفون) مع السحابة.
/// التحقق من الصلاحيات يتم في [GroupRules] محليًا وفي قواعد الأمان على الخادم.
abstract class GroupGateway {
  Future<void> create(String id, GroupState state, {required String createdBy});
  Future<void> update(String id, GroupState state);

  /// حذف المجموعة (عند مغادرة آخر عضو).
  Future<void> delete(String id);
}

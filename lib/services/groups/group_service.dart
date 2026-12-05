import 'package:uuid/uuid.dart';

import '../../domain/entities/conversation.dart';
import '../../domain/group_rules.dart';
import '../../domain/repositories/chat_local_store.dart';
import '../../domain/repositories/group_gateway.dart';

/// ينسّق [GroupRules] مع السحابة والتخزين المحلي. السحابة أولًا: عند فشلها لا يتغيّر شيء محليًا.
/// يرمي [GroupRuleException] عند مخالفة القواعد، وما يرميه [GroupGateway] عند فشل الشبكة.
class GroupService {
  GroupService({
    required this.myUid,
    required ChatLocalStore store,
    required GroupGateway gateway,
    String Function()? newId,
  })  : _store = store,
        _gateway = gateway,
        _newId = newId ?? (() => const Uuid().v4());

  final String myUid;
  final ChatLocalStore _store;
  final GroupGateway _gateway;
  final String Function() _newId;

  /// ينشئ مجموعة ويعيد معرّفها.
  Future<String> createGroup({required String title, required List<String> memberIds}) async {
    final state = GroupRules.create(creatorId: myUid, otherMemberIds: memberIds, title: title);
    final id = _newId();
    await _gateway.create(id, state, createdBy: myUid);
    await _store.upsertConversation(
      id: id,
      kind: ConversationKind.group,
      memberIds: state.memberIds,
      adminIds: state.adminIds,
      title: state.title,
    );
    return id;
  }

  Future<void> addMembers(String id, List<String> uids) =>
      _mutate(id, (g) => GroupRules.addMembers(g, by: myUid, uids: uids));

  Future<void> removeMember(String id, String uid) =>
      _mutate(id, (g) => GroupRules.removeMember(g, by: myUid, uid: uid));

  Future<void> promote(String id, String uid) => _mutate(id, (g) => GroupRules.promote(g, by: myUid, uid: uid));

  Future<void> demote(String id, String uid) => _mutate(id, (g) => GroupRules.demote(g, by: myUid, uid: uid));

  Future<void> rename(String id, String title) => _mutate(id, (g) => GroupRules.rename(g, by: myUid, title: title));

  /// مغادرة المجموعة: تُحذف محليًا بعد نجاح السحابة. آخر عضو يغادر يحذفها من السحابة.
  Future<void> leave(String id) async {
    final g = await _load(id);
    final next = GroupRules.leave(g, uid: myUid);
    if (next == null) {
      await _gateway.delete(id);
    } else {
      await _gateway.update(id, next);
    }
    await _store.deleteConversation(id);
  }

  Future<void> _mutate(String id, GroupState Function(GroupState) change) async {
    final next = change(await _load(id));
    await _gateway.update(id, next);
    await _store.updateGroupInfo(id, title: next.title, memberIds: next.memberIds, adminIds: next.adminIds);
  }

  Future<GroupState> _load(String id) async {
    final c = await _store.getConversation(id);
    if (c == null || c.kind != ConversationKind.group) throw const GroupRuleException(GroupErrorCode.notFound);
    return GroupState(title: c.title ?? '', memberIds: c.memberIds, adminIds: c.adminIds);
  }
}

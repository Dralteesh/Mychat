import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/groups/group_service.dart';
import 'group_providers.dart';
import 'group_ui_error.dart';
import 'member_lookup.dart';

class GroupInfoState extends Equatable {
  const GroupInfoState({this.busy = false, this.error});

  final bool busy;
  final GroupUiError? error;

  @override
  List<Object?> get props => [busy, error];
}

/// عمليات شاشة معلومات المجموعة. كل عملية تعيد true عند النجاح، وإلا يبقى الخطأ في الحالة.
class GroupInfoController extends StateNotifier<GroupInfoState> {
  GroupInfoController({required this.groupId, required GroupService? groups, required MemberLookup? lookup})
      : _groups = groups,
        _lookup = lookup,
        super(const GroupInfoState());

  final String groupId;
  final GroupService? _groups;
  final MemberLookup? _lookup;

  Future<bool> _run(Future<void> Function(GroupService s) op) async {
    if (state.busy) return false;
    final groups = _groups;
    if (groups == null) {
      state = const GroupInfoState(error: GroupUiError.unavailable);
      return false;
    }
    state = const GroupInfoState(busy: true);
    try {
      await op(groups);
      if (mounted) state = const GroupInfoState();
      return true;
    } catch (e) {
      if (mounted) state = GroupInfoState(error: groupUiErrorOf(e));
      return false;
    }
  }

  /// [currentMembers] لرفض المضاف مسبقًا قبل أي طلب شبكة إضافي.
  Future<bool> addByPhone(String raw, {required Set<String> currentMembers}) async {
    final lookup = _lookup;
    if (lookup == null) {
      state = const GroupInfoState(error: GroupUiError.unavailable);
      return false;
    }
    if (state.busy) return false;
    state = const GroupInfoState(busy: true);
    final r = await lookup.find(raw, exclude: currentMembers);
    if (!mounted) return false;
    if (r.user == null) {
      state = GroupInfoState(error: r.error);
      return false;
    }
    state = const GroupInfoState();
    return _run((s) => s.addMembers(groupId, [r.user!.uid]));
  }

  Future<bool> remove(String uid) => _run((s) => s.removeMember(groupId, uid));
  Future<bool> promote(String uid) => _run((s) => s.promote(groupId, uid));
  Future<bool> demote(String uid) => _run((s) => s.demote(groupId, uid));
  Future<bool> rename(String title) => _run((s) => s.rename(groupId, title));
  Future<bool> leave() => _run((s) => s.leave(groupId));
}

final groupInfoControllerProvider =
    StateNotifierProvider.autoDispose.family<GroupInfoController, GroupInfoState, String>(
  (ref, id) => GroupInfoController(
    groupId: id,
    groups: ref.watch(groupServiceProvider),
    lookup: ref.watch(memberLookupProvider),
  ),
);

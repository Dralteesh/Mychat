import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/user.dart';
import '../../services/groups/group_service.dart';
import 'group_providers.dart';
import 'group_ui_error.dart';
import 'member_lookup.dart';

class NewGroupState extends Equatable {
  const NewGroupState({this.members = const [], this.busy = false, this.error});

  final List<AppUser> members;
  final bool busy;
  final GroupUiError? error;

  NewGroupState copyWith({List<AppUser>? members, bool? busy, GroupUiError? error, bool clearError = false}) =>
      NewGroupState(
        members: members ?? this.members,
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
      );

  @override
  List<Object?> get props => [members, busy, error];
}

class NewGroupController extends StateNotifier<NewGroupState> {
  NewGroupController({required MemberLookup? lookup, required GroupService? groups})
      : _lookup = lookup,
        _groups = groups,
        super(const NewGroupState());

  final MemberLookup? _lookup;
  final GroupService? _groups;

  Future<void> addByPhone(String raw) async {
    if (state.busy) return;
    final lookup = _lookup;
    if (lookup == null) {
      state = state.copyWith(error: GroupUiError.unavailable);
      return;
    }
    state = state.copyWith(busy: true, clearError: true);
    final r = await lookup.find(raw, exclude: {for (final m in state.members) m.uid});
    if (!mounted) return;
    state = r.user == null
        ? state.copyWith(busy: false, error: r.error)
        : state.copyWith(busy: false, members: [...state.members, r.user!]);
  }

  void remove(String uid) {
    state = state.copyWith(members: state.members.where((m) => m.uid != uid).toList(), clearError: true);
  }

  /// يعيد معرّف المجموعة عند النجاح.
  Future<String?> create(String title) async {
    if (state.busy) return null;
    final groups = _groups;
    if (groups == null) {
      state = state.copyWith(error: GroupUiError.unavailable);
      return null;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      final id = await groups.createGroup(title: title, memberIds: [for (final m in state.members) m.uid]);
      if (mounted) state = state.copyWith(busy: false);
      return id;
    } catch (e) {
      if (mounted) state = state.copyWith(busy: false, error: groupUiErrorOf(e));
      return null;
    }
  }
}

final newGroupControllerProvider = StateNotifierProvider.autoDispose<NewGroupController, NewGroupState>(
  (ref) => NewGroupController(lookup: ref.watch(memberLookupProvider), groups: ref.watch(groupServiceProvider)),
);

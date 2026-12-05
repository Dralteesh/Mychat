import 'package:equatable/equatable.dart';

enum GroupErrorCode {
  invalidTitle,
  tooFewMembers,
  tooManyMembers,
  notAdmin,
  notMember,
  alreadyMember,
  cannotRemoveSelf,
  notFound,
}

class GroupRuleException implements Exception {
  const GroupRuleException(this.code);
  final GroupErrorCode code;

  @override
  String toString() => 'GroupRuleException(${code.name})';
}

/// حالة المجموعة (الأعضاء والمشرفون). الترتيب = ترتيب الانضمام، وهو أساس اختيار مشرف بديل.
class GroupState extends Equatable {
  const GroupState({required this.title, required this.memberIds, required this.adminIds});

  final String title;
  final List<String> memberIds;
  final List<String> adminIds;

  bool isMember(String uid) => memberIds.contains(uid);
  bool isAdmin(String uid) => adminIds.contains(uid);

  GroupState copyWith({String? title, List<String>? memberIds, List<String>? adminIds}) => GroupState(
        title: title ?? this.title,
        memberIds: memberIds ?? this.memberIds,
        adminIds: adminIds ?? this.adminIds,
      );

  @override
  List<Object?> get props => [title, memberIds, adminIds];
}

/// قواعد المجموعات: منطق خالص بلا اعتماد على Flutter أو Firebase.
/// كل دالة تعيد حالة جديدة أو ترمي [GroupRuleException].
class GroupRules {
  const GroupRules._();

  static const titleMax = 40;

  /// الحد الأدنى للأعضاء شاملًا المنشئ.
  static const minMembers = 3;
  static const maxMembers = 256;

  /// يطوي المسافات ويتحقق من الطول (1 إلى 40). يعيد null إن كان غير صالح.
  static String? normalizeTitle(String input) {
    final t = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    final n = t.runes.length;
    return (n >= 1 && n <= titleMax) ? t : null;
  }

  /// ينشئ مجموعة: المنشئ مشرف وأول عضو، ويُزال التكرار مع حفظ الترتيب.
  static GroupState create({required String creatorId, required Iterable<String> otherMemberIds, required String title}) {
    final t = normalizeTitle(title);
    if (t == null) throw const GroupRuleException(GroupErrorCode.invalidTitle);
    final members = _unique([creatorId, ...otherMemberIds]);
    if (members.length < minMembers) throw const GroupRuleException(GroupErrorCode.tooFewMembers);
    if (members.length > maxMembers) throw const GroupRuleException(GroupErrorCode.tooManyMembers);
    return GroupState(title: t, memberIds: members, adminIds: [creatorId]);
  }

  /// المشرف فقط يضيف. من هو عضو مسبقًا يُتجاهل بصمت.
  static GroupState addMembers(GroupState g, {required String by, required Iterable<String> uids}) {
    _requireAdmin(g, by);
    final members = _unique([...g.memberIds, ...uids]);
    if (members.length > maxMembers) throw const GroupRuleException(GroupErrorCode.tooManyMembers);
    return g.copyWith(memberIds: members);
  }

  /// المشرف فقط يزيل غيره. إزالة النفس تتم عبر [leave].
  static GroupState removeMember(GroupState g, {required String by, required String uid}) {
    _requireAdmin(g, by);
    if (by == uid) throw const GroupRuleException(GroupErrorCode.cannotRemoveSelf);
    if (!g.isMember(uid)) throw const GroupRuleException(GroupErrorCode.notMember);
    return _without(g, uid);
  }

  /// المغادرة. إن غادر آخر مشرف يُرقّى أقدم عضو متبقٍ. تعيد null إن لم يبقَ أحد.
  static GroupState? leave(GroupState g, {required String uid}) {
    if (!g.isMember(uid)) throw const GroupRuleException(GroupErrorCode.notMember);
    final rest = _without(g, uid);
    if (rest.memberIds.isEmpty) return null;
    if (rest.adminIds.isEmpty) return rest.copyWith(adminIds: [rest.memberIds.first]);
    return rest;
  }

  static GroupState promote(GroupState g, {required String by, required String uid}) {
    _requireAdmin(g, by);
    if (!g.isMember(uid)) throw const GroupRuleException(GroupErrorCode.notMember);
    return g.copyWith(adminIds: _unique([...g.adminIds, uid]));
  }

  /// خفض مشرف. لا يُسمح بترك المجموعة دون مشرف.
  static GroupState demote(GroupState g, {required String by, required String uid}) {
    _requireAdmin(g, by);
    final admins = g.adminIds.where((a) => a != uid).toList();
    if (admins.isEmpty) throw const GroupRuleException(GroupErrorCode.notAdmin);
    return g.copyWith(adminIds: admins);
  }

  static GroupState rename(GroupState g, {required String by, required String title}) {
    _requireAdmin(g, by);
    final t = normalizeTitle(title);
    if (t == null) throw const GroupRuleException(GroupErrorCode.invalidTitle);
    return g.copyWith(title: t);
  }

  static void _requireAdmin(GroupState g, String uid) {
    if (!g.isMember(uid)) throw const GroupRuleException(GroupErrorCode.notMember);
    if (!g.isAdmin(uid)) throw const GroupRuleException(GroupErrorCode.notAdmin);
  }

  static GroupState _without(GroupState g, String uid) => g.copyWith(
        memberIds: g.memberIds.where((m) => m != uid).toList(),
        adminIds: g.adminIds.where((a) => a != uid).toList(),
      );

  static List<String> _unique(Iterable<String> ids) => ids.toSet().toList();
}

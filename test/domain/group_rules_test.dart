import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/group_rules.dart';

GroupState base() => GroupRules.create(creatorId: 'a', otherMemberIds: ['b', 'c'], title: 'أصدقاء');

Matcher fails(GroupErrorCode c) =>
    throwsA(isA<GroupRuleException>().having((e) => e.code, 'code', c));

void main() {
  group('normalizeTitle', () {
    test('يطوي المسافات ويقص', () => expect(GroupRules.normalizeTitle('  فريق   العمل '), 'فريق العمل'));
    test('فارغ مرفوض', () => expect(GroupRules.normalizeTitle('   '), isNull));
    test('حرف واحد مقبول', () => expect(GroupRules.normalizeTitle('x'), 'x'));
    test('أطول من الحد مرفوض', () => expect(GroupRules.normalizeTitle('a' * 41), isNull));
    test('الحد الأقصى مقبول', () => expect(GroupRules.normalizeTitle('a' * 40), 'a' * 40));
  });

  group('create', () {
    test('المنشئ مشرف وأول عضو', () {
      final g = base();
      expect(g.memberIds, ['a', 'b', 'c']);
      expect(g.adminIds, ['a']);
      expect(g.title, 'أصدقاء');
    });
    test('يزيل التكرار ويحسب المنشئ', () {
      final g = GroupRules.create(creatorId: 'a', otherMemberIds: ['a', 'b', 'b', 'c'], title: 't');
      expect(g.memberIds, ['a', 'b', 'c']);
    });
    test('عنوان غير صالح', () {
      expect(() => GroupRules.create(creatorId: 'a', otherMemberIds: ['b', 'c'], title: ' '), fails(GroupErrorCode.invalidTitle));
    });
    test('أعضاء قليلون', () {
      expect(() => GroupRules.create(creatorId: 'a', otherMemberIds: ['b'], title: 't'), fails(GroupErrorCode.tooFewMembers));
      expect(() => GroupRules.create(creatorId: 'a', otherMemberIds: ['a', 'b'], title: 't'), fails(GroupErrorCode.tooFewMembers));
    });
    test('أعضاء كثيرون', () {
      final many = List.generate(GroupRules.maxMembers, (i) => 'u$i');
      expect(() => GroupRules.create(creatorId: 'a', otherMemberIds: many, title: 't'), fails(GroupErrorCode.tooManyMembers));
    });
  });

  group('addMembers', () {
    test('المشرف يضيف ويُتجاهل الموجود', () {
      final g = GroupRules.addMembers(base(), by: 'a', uids: ['c', 'd']);
      expect(g.memberIds, ['a', 'b', 'c', 'd']);
    });
    test('غير المشرف مرفوض', () {
      expect(() => GroupRules.addMembers(base(), by: 'b', uids: ['d']), fails(GroupErrorCode.notAdmin));
    });
    test('غير العضو مرفوض', () {
      expect(() => GroupRules.addMembers(base(), by: 'z', uids: ['d']), fails(GroupErrorCode.notMember));
    });
    test('تجاوز السقف', () {
      final many = List.generate(GroupRules.maxMembers, (i) => 'u$i');
      expect(() => GroupRules.addMembers(base(), by: 'a', uids: many), fails(GroupErrorCode.tooManyMembers));
    });
  });

  group('removeMember', () {
    test('المشرف يزيل عضوًا', () {
      expect(GroupRules.removeMember(base(), by: 'a', uid: 'b').memberIds, ['a', 'c']);
    });
    test('إزالة مشرف آخر تحذفه من المشرفين', () {
      final g = GroupRules.promote(base(), by: 'a', uid: 'b');
      final r = GroupRules.removeMember(g, by: 'a', uid: 'b');
      expect(r.adminIds, ['a']);
    });
    test('لا يزيل نفسه', () {
      expect(() => GroupRules.removeMember(base(), by: 'a', uid: 'a'), fails(GroupErrorCode.cannotRemoveSelf));
    });
    test('غير المشرف مرفوض', () {
      expect(() => GroupRules.removeMember(base(), by: 'b', uid: 'c'), fails(GroupErrorCode.notAdmin));
    });
    test('غير عضو', () {
      expect(() => GroupRules.removeMember(base(), by: 'a', uid: 'z'), fails(GroupErrorCode.notMember));
    });
  });

  group('leave', () {
    test('عضو عادي يغادر', () {
      final r = GroupRules.leave(base(), uid: 'b')!;
      expect(r.memberIds, ['a', 'c']);
      expect(r.adminIds, ['a']);
    });
    test('آخر مشرف يغادر فيُرقّى أقدم عضو', () {
      final r = GroupRules.leave(base(), uid: 'a')!;
      expect(r.memberIds, ['b', 'c']);
      expect(r.adminIds, ['b']);
    });
    test('بقاء مشرف آخر لا يرقّي أحدًا', () {
      final g = GroupRules.promote(base(), by: 'a', uid: 'c');
      final r = GroupRules.leave(g, uid: 'a')!;
      expect(r.adminIds, ['c']);
    });
    test('آخر عضو يغادر ← null', () {
      final g = const GroupState(title: 't', memberIds: ['a'], adminIds: ['a']);
      expect(GroupRules.leave(g, uid: 'a'), isNull);
    });
    test('غير عضو', () {
      expect(() => GroupRules.leave(base(), uid: 'z'), fails(GroupErrorCode.notMember));
    });
  });

  group('promote / demote / rename', () {
    test('ترقية دون تكرار', () {
      final g = GroupRules.promote(GroupRules.promote(base(), by: 'a', uid: 'b'), by: 'a', uid: 'b');
      expect(g.adminIds, ['a', 'b']);
    });
    test('ترقية غير عضو', () {
      expect(() => GroupRules.promote(base(), by: 'a', uid: 'z'), fails(GroupErrorCode.notMember));
    });
    test('خفض مشرف', () {
      final g = GroupRules.promote(base(), by: 'a', uid: 'b');
      expect(GroupRules.demote(g, by: 'a', uid: 'b').adminIds, ['a']);
    });
    test('لا يُترك دون مشرف', () {
      expect(() => GroupRules.demote(base(), by: 'a', uid: 'a'), fails(GroupErrorCode.notAdmin));
    });
    test('إعادة التسمية للمشرف فقط', () {
      expect(GroupRules.rename(base(), by: 'a', title: ' جديد ').title, 'جديد');
      expect(() => GroupRules.rename(base(), by: 'b', title: 'x'), fails(GroupErrorCode.notAdmin));
      expect(() => GroupRules.rename(base(), by: 'a', title: ''), fails(GroupErrorCode.invalidTitle));
    });
  });
}

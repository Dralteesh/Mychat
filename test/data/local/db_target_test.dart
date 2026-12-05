import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/db_target.dart';

void main() {
  group('resolveDbTarget', () {
    DbTarget r({bool ready = true, bool loading = false, String? uid, String? last}) =>
        resolveDbTarget(firebaseReady: ready, authLoading: loading, uid: uid, lastUid: last);

    test('بلا Firebase: القاعدة المحلية القديمة', () {
      expect(r(ready: false), const DbTarget.local());
      expect(r(ready: false, uid: 'a', last: 'b'), const DbTarget.local());
      expect(const DbTarget.local().fileName, 'mychat.sqlite');
    });

    test('مسجّل: ملف الحساب', () {
      final t = r(uid: 'abc123');
      expect(t, const DbTarget.account('abc123'));
      expect(t.fileName, 'mychat_abc123.sqlite');
    });

    test('غير مسجّل: لا قاعدة دائمة (ذاكرة)', () {
      expect(r(), const DbTarget.none());
      expect(r(uid: ''), const DbTarget.none());
      expect(r(last: 'old'), const DbTarget.none()); // الحالة مُحمَّلة وليست محمّلة الآن
      expect(const DbTarget.none().fileName, isNull);
    });

    test('أثناء استعادة الجلسة: آخر حساب معروف أو لا شيء', () {
      expect(r(loading: true, last: 'abc'), const DbTarget.account('abc'));
      expect(r(loading: true), const DbTarget.none());
      expect(r(loading: true, last: ''), const DbTarget.none());
    });

    test('تغيّر الحساب يغيّر الملف', () {
      expect(r(uid: 'a').fileName, isNot(r(uid: 'b').fileName));
    });
  });

  group('safeUidSegment', () {
    test('الحروف والأرقام و- تبقى', () {
      expect(safeUidSegment('Ab9-z'), 'Ab9-z');
    });

    test('غير الآمن يُرمَّز ولا يحتوي فواصل مسار', () {
      final s = safeUidSegment('a/b\\c.d e');
      expect(s, isNot(contains('/')));
      expect(s, isNot(contains('\\')));
      expect(s, isNot(contains('.')));
      expect(s, isNot(contains(' ')));
    });

    test('التحويل فريد: لا يتصادم uidان مختلفان', () {
      final inputs = ['a_b', 'a-b', 'a.b', 'a_x2e_b', 'a/b', 'a b'];
      final outputs = inputs.map(safeUidSegment).toSet();
      expect(outputs.length, inputs.length);
    });
  });
}

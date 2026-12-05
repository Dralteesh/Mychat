import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/chats/scroll_to_latest.dart';

List<MsgRef> msgs(List<String> spec) => [for (var i = 0; i < spec.length; i++) MsgRef('m$i', spec[i])];

void main() {
  group('NewMessageCounter', () {
    test('أول تحميل: لا عدّ', () {
      final c = NewMessageCounter();
      expect(c.onMessages(msgs(['a', 'b']), me: 'me', away: true), isFalse);
      expect(c.pending, 0);
    });

    test('وارد أثناء الابتعاد يزيد العدّاد ولا ينزل تلقائيًا', () {
      final c = NewMessageCounter()..onMessages(msgs(['a']), me: 'me', away: true);
      expect(c.onMessages(msgs(['a', 'b', 'b']), me: 'me', away: true), isFalse);
      expect(c.pending, 2);
    });

    test('وارد أثناء البقاء في الأسفل لا يُعدّ', () {
      final c = NewMessageCounter()..onMessages(msgs(['a']), me: 'me', away: false);
      c.onMessages(msgs(['a', 'b']), me: 'me', away: false);
      expect(c.pending, 0);
    });

    test('رسالتي الجديدة تطلب النزول التلقائي ولا تُعدّ', () {
      final c = NewMessageCounter()..onMessages(msgs(['a']), me: 'me', away: true);
      expect(c.onMessages(msgs(['a', 'me']), me: 'me', away: true), isTrue);
      expect(c.pending, 0);
    });

    test('تراكم عبر عدة تحديثات ثم reset', () {
      final c = NewMessageCounter()..onMessages(msgs(['a']), me: 'me', away: true);
      c.onMessages(msgs(['a', 'b']), me: 'me', away: true);
      c.onMessages(msgs(['a', 'b', 'b']), me: 'me', away: true);
      expect(c.pending, 2);
      c.reset();
      expect(c.pending, 0);
    });

    test('نفس الرسالة الأحدث (تحديث حالة) لا يغيّر شيئًا', () {
      final c = NewMessageCounter()..onMessages(msgs(['a', 'b']), me: 'me', away: true);
      expect(c.onMessages(msgs(['a', 'b']), me: 'me', away: true), isFalse);
      expect(c.pending, 0);
    });

    test('القائمة الفارغة تصفّر', () {
      final c = NewMessageCounter()..onMessages(msgs(['a']), me: 'me', away: true);
      c.onMessages(msgs(['a', 'b']), me: 'me', away: true);
      c.onMessages(const [], me: 'me', away: true);
      expect(c.pending, 0);
    });
  });

  test('isAwayFromLatest', () {
    expect(isAwayFromLatest(0), isFalse);
    expect(isAwayFromLatest(240), isFalse);
    expect(isAwayFromLatest(241), isTrue);
  });

  group('ScrollToLatestButton', () {
    Widget host({required bool visible, required int count, required VoidCallback onTap}) => MaterialApp(
          home: Scaffold(body: Center(child: ScrollToLatestButton(visible: visible, count: count, onPressed: onTap))),
        );

    testWidgets('يعرض العدد ويستجيب للضغط', (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(visible: true, count: 3, onTap: () => taps++));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      await tester.tap(find.byType(FloatingActionButton));
      expect(taps, 1);
    });

    testWidgets('99+ عند التجاوز، وبلا شارة عند الصفر', (tester) async {
      await tester.pumpWidget(host(visible: true, count: 150, onTap: () {}));
      await tester.pumpAndSettle();
      expect(find.text('99+'), findsOneWidget);
      await tester.pumpWidget(host(visible: true, count: 0, onTap: () {}));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsNothing);
    });

    testWidgets('مخفي = لا يستجيب للضغط', (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(visible: false, count: 0, onTap: () => taps++));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton), warnIfMissed: false);
      expect(taps, 0);
    });
  });
}

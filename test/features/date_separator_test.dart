import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/chats/date_separator.dart';

void main() {
  final now = DateTime(2026, 12, 5, 14, 30);

  group('needsDateHeader', () {
    test('أول رسالة تأخذ فاصلًا', () {
      expect(needsDateHeader(older: null, current: now), isTrue);
    });
    test('نفس اليوم بلا فاصل ولو اختلفت الساعة', () {
      expect(needsDateHeader(older: DateTime(2026, 12, 5, 0, 1), current: DateTime(2026, 12, 5, 23, 59)), isFalse);
    });
    test('يوم مختلف بفاصل (حتى بعد منتصف الليل بدقيقة)', () {
      expect(needsDateHeader(older: DateTime(2026, 12, 4, 23, 59), current: DateTime(2026, 12, 5, 0, 1)), isTrue);
    });
    test('نفس اليوم من شهر/سنة مختلفة ليس نفس اليوم', () {
      expect(needsDateHeader(older: DateTime(2025, 12, 5), current: DateTime(2026, 12, 5)), isTrue);
    });
  });

  group('dayLabel', () {
    test('اليوم وأمس بالعربية والإنجليزية', () {
      expect(dayLabel(now, languageCode: 'ar', now: now), 'اليوم');
      expect(dayLabel(DateTime(2026, 12, 4, 9), languageCode: 'ar', now: now), 'أمس');
      expect(dayLabel(now, languageCode: 'en', now: now), 'Today');
      expect(dayLabel(DateTime(2026, 12, 4, 9), languageCode: 'en', now: now), 'Yesterday');
    });
    test('أمس عبر حدود الشهر', () {
      expect(dayLabel(DateTime(2026, 11, 30), languageCode: 'en', now: DateTime(2026, 12, 1, 8)), 'Yesterday');
    });
    test('أقدم من أمس: تاريخ كامل', () {
      expect(dayLabel(DateTime(2026, 11, 20), languageCode: 'en', now: now), 'November 20, 2026');
    });
  });

  group('الواجهة', () {
    testWidgets('WithDateHeader يعرض الفاصل عند تغيّر اليوم فقط', (tester) async {
      Widget host(DateTime? older) => MaterialApp(
            home: Scaffold(
              body: WithDateHeader(current: DateTime.now(), older: older, child: const Text('رسالة')),
            ),
          );
      await tester.pumpWidget(host(DateTime.now().subtract(const Duration(days: 3))));
      expect(find.byType(DateSeparator), findsOneWidget);
      expect(find.text('رسالة'), findsOneWidget);

      await tester.pumpWidget(host(DateTime.now()));
      expect(find.byType(DateSeparator), findsNothing);
    });
  });
}

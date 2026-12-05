import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/theme/app_theme.dart';
import 'package:mychat/core/theme/app_tokens.dart';
import 'package:mychat/core/widgets/app_bottom_sheet.dart';
import 'package:mychat/core/widgets/app_card.dart';
import 'package:mychat/core/widgets/app_chip.dart';
import 'package:mychat/core/widgets/app_text_field.dart';

Widget host(Widget child) => MaterialApp(theme: AppTheme.light(), home: Scaffold(body: child));

void main() {
  group('AppTextField', () {
    testWidgets('يعرض التسمية والخطأ بدل النص المساعد', (tester) async {
      final c = TextEditingController();
      await tester.pumpWidget(host(AppTextField(controller: c, label: 'الاسم', helper: 'مساعد', errorText: 'خطأ')));
      expect(find.text('الاسم'), findsOneWidget);
      expect(find.text('خطأ'), findsOneWidget);
      expect(find.text('مساعد'), findsNothing);
    });

    testWidgets('زر المسح يظهر عند وجود نص ويفرّغ الحقل ويُبلّغ onChanged', (tester) async {
      final c = TextEditingController();
      String? last;
      await tester.pumpWidget(host(AppTextField(controller: c, clearable: true, onChanged: (v) => last = v)));
      expect(find.byIcon(Icons.close), findsNothing);
      await tester.enterText(find.byType(TextField), 'مرحبا');
      await tester.pump();
      expect(find.byIcon(Icons.close), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(c.text, '');
      expect(last, '');
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets('العدّاد يحسب الأحرف ويُقيَّد الطول', (tester) async {
      final c = TextEditingController();
      await tester.pumpWidget(host(AppTextField(controller: c, maxLength: 5, showCounter: true)));
      await tester.enterText(find.byType(TextField), 'abcdefgh');
      await tester.pump();
      expect(c.text, 'abcde');
      expect(find.text('5/5'), findsOneWidget);
    });

    testWidgets('كلمة المرور: إخفاء ثم إظهار', (tester) async {
      final c = TextEditingController(text: 'x');
      await tester.pumpWidget(host(AppTextField(controller: c, obscure: true)));
      expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isFalse);
    });
  });

  group('AppCard', () {
    testWidgets('قابلة للضغط وبحدّ أدنى للمس', (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(AppCard(onTap: () => taps++, padding: EdgeInsets.zero, child: const Text('x'))));
      await tester.tap(find.text('x'));
      expect(taps, 1);
      expect(tester.getSize(find.byType(InkWell)).height, greaterThanOrEqualTo(Sizes.minTouch));
    });

    testWidgets('بلا onTap لا تحتوي InkWell', (tester) async {
      await tester.pumpWidget(host(const AppCard(child: Text('x'))));
      expect(find.byType(InkWell), findsNothing);
    });
  });

  group('AppChip', () {
    testWidgets('للعرض فقط: لا تستجيب للضغط', (tester) async {
      await tester.pumpWidget(host(const AppChip(label: 'مشرف', tone: AppChipTone.info)));
      expect(find.byType(InkWell), findsNothing);
      expect(find.text('مشرف'), findsOneWidget);
    });

    testWidgets('للتصفية: تستجيب وحجم اللمس 48 وتتلوّن عند التحديد', (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(AppChip(label: 'غير مقروء', selected: true, onTap: () => taps++)));
      await tester.tap(find.text('غير مقروء'));
      expect(taps, 1);
      expect(tester.getSize(find.byType(InkWell)).height, greaterThanOrEqualTo(Sizes.minTouch));
      final box = tester.widget<Container>(find.descendant(of: find.byType(InkWell), matching: find.byType(Container)).first);
      final scheme = AppTheme.light().colorScheme;
      expect((box.decoration! as BoxDecoration).color, scheme.secondaryContainer);
    });
  });

  group('BottomSheet', () {
    testWidgets('قائمة الإجراءات تعيد قيمة الخيار المضغوط', (tester) async {
      String? picked;
      await tester.pumpWidget(host(Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => picked = await showAppActionSheet<String>(
            ctx,
            title: 'خيارات',
            actions: const [
              AppSheetAction(value: 'reply', label: 'رد', icon: Icons.reply),
              AppSheetAction(value: 'delete', label: 'حذف', icon: Icons.delete, destructive: true),
            ],
          ),
          child: const Text('افتح'),
        ),
      )));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      expect(find.text('خيارات'), findsOneWidget);
      await tester.tap(find.text('حذف'));
      await tester.pumpAndSettle();
      expect(picked, 'delete');
    });

    testWidgets('الإغلاق بلا اختيار يعيد null', (tester) async {
      String? picked = 'unset';
      await tester.pumpWidget(host(Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => picked = await showAppActionSheet<String>(
            ctx,
            actions: const [AppSheetAction(value: 'a', label: 'أ')],
          ),
          child: const Text('افتح'),
        ),
      )));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10)); // خارج الورقة
      await tester.pumpAndSettle();
      expect(picked, isNull);
    });
  });
}

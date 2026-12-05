import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/theme/app_theme.dart';
import 'package:mychat/core/theme/app_tokens.dart';
import 'package:mychat/core/widgets/app_button.dart';
import 'package:mychat/core/widgets/feedback.dart';
import 'package:mychat/core/widgets/state_views.dart';
import 'package:mychat/core/widgets/ui_strings.dart';

Widget host(Widget child, {ThemeData? theme}) =>
    MaterialApp(theme: theme ?? AppTheme.light(), home: Scaffold(body: child));

void main() {
  group('الثيم', () {
    test('الامتداد الدلالي موجود في الفاتح والداكن بقيم مختلفة', () {
      final l = AppTheme.light().extension<AppColors>()!;
      final d = AppTheme.dark().extension<AppColors>()!;
      expect(l.success, isNot(d.success));
      expect(l.warning, isNot(d.warning));
    });

    test('lerp وcopyWith', () {
      final mid = AppColors.light.lerp(AppColors.dark, 0.5);
      expect(mid.success, Color.lerp(AppColors.light.success, AppColors.dark.success, 0.5));
      expect(AppColors.light.copyWith(info: Colors.red).info, Colors.red);
      expect(AppColors.light.lerp(null, 0.5), AppColors.light);
    });
  });

  group('AppButton', () {
    testWidgets('يستدعي الضغط، وحجمه لا يقل عن 48', (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(AppButton(label: 'حفظ', onPressed: () => taps++)));
      await tester.tap(find.text('حفظ'));
      expect(taps, 1);
      expect(tester.getSize(find.byType(FilledButton)).height, greaterThanOrEqualTo(Sizes.minTouch));
    });

    testWidgets('التحميل يعطّل الضغط ويخفي النص', (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(AppButton(label: 'حفظ', loading: true, onPressed: () => taps++)));
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      expect(taps, 0);
      expect(find.text('حفظ'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('الأنواع الأربعة تُبنى بالأدوات المتوقعة', (tester) async {
      Future<void> pumpKind(AppButtonKind k) => tester.pumpWidget(host(AppButton(label: 'x', kind: k, onPressed: () {})));
      await pumpKind(AppButtonKind.secondary);
      expect(find.byType(OutlinedButton), findsOneWidget);
      await pumpKind(AppButtonKind.text);
      expect(find.byType(TextButton), findsOneWidget);
      await pumpKind(AppButtonKind.danger);
      expect(find.byType(FilledButton), findsOneWidget);
      await pumpKind(AppButtonKind.primary);
      expect(find.byType(FilledButton), findsOneWidget);
    });
  });

  group('حالات الواجهة', () {
    testWidgets('الحالة الفارغة: عنوان ورسالة وزر', (tester) async {
      var acted = false;
      await tester.pumpWidget(host(AppEmptyState(
        icon: Icons.chat_bubble_outline,
        title: 'لا محادثات',
        message: 'ابدأ محادثة جديدة',
        actionLabel: 'جديد',
        onAction: () => acted = true,
      )));
      expect(find.text('لا محادثات'), findsOneWidget);
      expect(find.text('ابدأ محادثة جديدة'), findsOneWidget);
      await tester.tap(find.text('جديد'));
      expect(acted, isTrue);
    });

    testWidgets('الحالة الفارغة بلا زر عند غياب الإجراء', (tester) async {
      await tester.pumpWidget(host(const AppEmptyState(icon: Icons.inbox, title: 'فارغ', actionLabel: 'x')));
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('الخطأ: إعادة المحاولة تستدعي الدالة', (tester) async {
      var retried = 0;
      await tester.pumpWidget(host(AppErrorState(onRetry: () => retried++)));
      expect(find.text('Something went wrong'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retried, 1);
    });

    testWidgets('الخطأ بلا onRetry: لا زر', (tester) async {
      await tester.pumpWidget(host(const AppErrorState(message: 'تعذّر')));
      expect(find.text('تعذّر'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('قائمة الهياكل تُبنى وتُنظَّف دون أخطاء', (tester) async {
      await tester.pumpWidget(host(const AppSkeletonList(count: 3)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AppSkeleton), findsNWidgets(9)); // 3 صفوف × (دائرة + سطران)
      await tester.pumpWidget(host(const SizedBox()));
    });
  });

  group('الحوار والإشعار', () {
    Future<bool?> openAndTap(WidgetTester tester, String tapText, {bool destructive = false}) async {
      bool? result;
      await tester.pumpWidget(host(Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => result = await showConfirmDialog(ctx, title: 'حذف؟', message: 'لا تراجع', destructive: destructive),
          child: const Text('افتح'),
        ),
      )));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      expect(find.text('حذف؟'), findsOneWidget);
      await tester.tap(find.text(tapText));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('التأكيد يعيد true', (tester) async {
      expect(await openAndTap(tester, 'Confirm'), isTrue);
    });

    testWidgets('الإلغاء يعيد false', (tester) async {
      expect(await openAndTap(tester, 'Cancel'), isFalse);
    });

    testWidgets('showAppSnack يعرض الرسالة والإجراء', (tester) async {
      var undone = false;
      await tester.pumpWidget(host(Builder(
        builder: (ctx) => TextButton(
          onPressed: () => showAppSnack(ctx, 'تم الحذف', kind: AppSnackKind.success, actionLabel: 'تراجع', onAction: () => undone = true),
          child: const Text('اعرض'),
        ),
      )));
      await tester.tap(find.text('اعرض'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('تم الحذف'), findsOneWidget);
      await tester.tap(find.text('تراجع'));
      expect(undone, isTrue);
    });
  });

  test('نصوص الواجهة بالعربية والإنجليزية', () {
    expect(UiStrings.forLanguage('ar').retry, 'إعادة المحاولة');
    expect(UiStrings.forLanguage('en').retry, 'Retry');
    expect(UiStrings.forLanguage('fr').cancel, 'Cancel');
  });
}

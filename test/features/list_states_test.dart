import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/widgets/state_views.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/features/calls/call_history_screen.dart';
import 'package:mychat/features/chats/chat_providers.dart';
import 'package:mychat/l10n/gen/app_localizations.dart';

Widget _app(Stream<List<Message>> Function() logs) => ProviderScope(
      overrides: [callLogsProvider.overrideWith((ref) => logs())],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: CallHistoryScreen(),
      ),
    );

void main() {
  testWidgets('سجل المكالمات الفارغ يعرض حالة فارغة', (tester) async {
    await tester.pumpWidget(_app(() => Stream.value(const <Message>[])));
    await tester.pumpAndSettle();
    expect(find.byType(AppEmptyState), findsOneWidget);
    expect(find.text('No calls yet'), findsOneWidget);
  });

  testWidgets('الخطأ يعرض حالة خطأ مع إعادة المحاولة', (tester) async {
    await tester.pumpWidget(_app(() => Stream<List<Message>>.error(Exception('x'))));
    await tester.pumpAndSettle();
    expect(find.byType(AppErrorState), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}

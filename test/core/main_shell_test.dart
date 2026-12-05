import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mychat/core/router/main_shell.dart';
import 'package:mychat/core/router/routes.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/features/chats/chat_providers.dart';

Conversation conv(String id, {int unread = 0, bool muted = false}) =>
    Conversation(id: id, kind: ConversationKind.direct, memberIds: const ['a', 'b'], unreadCount: unread, isMuted: muted);

void main() {
  group('tabIndexForLocation', () {
    test('المسارات الأربعة', () {
      expect(tabIndexForLocation(Routes.chats), 0);
      expect(tabIndexForLocation(Routes.callHistory), 1);
      expect(tabIndexForLocation(Routes.connection), 2);
      expect(tabIndexForLocation(Routes.settings), 3);
    });
    test('مسارات فرعية وغير تبويبية', () {
      expect(tabIndexForLocation('/settings/profile'), 3);
      expect(tabIndexForLocation('/chat/abc'), isNull);
      expect(tabIndexForLocation('/chats-archive'), isNull);
    });
  });

  group('unreadBadgeCount', () {
    test('يجمع غير المقروء ويتجاهل المكتومة', () {
      expect(unreadBadgeCount([conv('1', unread: 2), conv('2', unread: 5, muted: true), conv('3', unread: 1)]), 3);
      expect(unreadBadgeCount(const []), 0);
    });
  });

  group('MainShell', () {
    Widget app(List<Conversation> convs) {
      final router = GoRouter(
        initialLocation: Routes.chats,
        routes: [
          ShellRoute(
            builder: (_, state, child) => MainShell(location: state.uri.path, child: child),
            routes: [
              for (final r in mainTabs) GoRoute(path: r, builder: (_, __) => Center(child: Text('page:$r'))),
            ],
          ),
        ],
      );
      return ProviderScope(
        overrides: [conversationsProvider.overrideWith((ref) => Stream.value(convs))],
        child: MaterialApp.router(routerConfig: router),
      );
    }

    testWidgets('التبديل بين التبويبات ويحدّد التبويب الحالي', (tester) async {
      await tester.pumpWidget(app(const []));
      await tester.pumpAndSettle();
      expect(find.text('page:${Routes.chats}'), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('page:${Routes.settings}'), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 3);

      await tester.tap(find.text('Calls'));
      await tester.pumpAndSettle();
      expect(find.text('page:${Routes.callHistory}'), findsOneWidget);
    });

    testWidgets('شارة غير المقروء على المحادثات', (tester) async {
      await tester.pumpWidget(app([conv('1', unread: 4), conv('2', unread: 2, muted: true)]));
      await tester.pumpAndSettle();
      expect(find.text('4'), findsWidgets);
      expect(find.text('6'), findsNothing);
    });

    testWidgets('بلا غير مقروء لا شارة', (tester) async {
      await tester.pumpWidget(app([conv('1')]));
      await tester.pumpAndSettle();
      expect(find.byType(Badge), findsWidgets);
      expect(tester.widget<Badge>(find.byType(Badge).first).isLabelVisible, isFalse);
    });
  });
}

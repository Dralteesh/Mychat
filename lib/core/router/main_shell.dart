import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/conversation.dart';
import '../../features/chats/chat_providers.dart';
import 'routes.dart';

/// مسارات التبويبات السفلية بالترتيب.
const mainTabs = [Routes.chats, Routes.callHistory, Routes.connection, Routes.settings];

/// فهرس التبويب لمسار معيّن (null = ليس تبويبًا). يطابق المسار نفسه أو ما تحته.
int? tabIndexForLocation(String path) {
  for (var i = 0; i < mainTabs.length; i++) {
    final t = mainTabs[i];
    if (path == t || path.startsWith('$t/')) return i;
  }
  return null;
}

/// مجموع غير المقروء للمحادثات غير المكتومة (يغذّي شارة تبويب المحادثات).
int unreadBadgeCount(Iterable<Conversation> conversations) =>
    conversations.where((c) => !c.isMuted).fold(0, (sum, c) => sum + c.unreadCount);

String _tabLabel(int i, String lang) {
  final ar = lang == 'ar';
  return switch (i) {
    0 => ar ? 'المحادثات' : 'Chats',
    1 => ar ? 'المكالمات' : 'Calls',
    2 => ar ? 'القريب' : 'Nearby',
    _ => ar ? 'الإعدادات' : 'Settings',
  };
}

/// هيكل التبويبات: يلفّ الشاشات الأربع الرئيسية بشريط تنقل سفلي (ShellRoute).
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = Localizations.localeOf(context).languageCode;
    final index = tabIndexForLocation(location) ?? 0;
    final unread = unreadBadgeCount(ref.watch(conversationsProvider).valueOrNull ?? const <Conversation>[]);

    Widget chatsIcon(IconData icon) => Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: Icon(icon),
        );

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          if (i != index) context.go(mainTabs[i]);
        },
        destinations: [
          NavigationDestination(
            icon: chatsIcon(Icons.chat_bubble_outline),
            selectedIcon: chatsIcon(Icons.chat_bubble),
            label: _tabLabel(0, lang),
          ),
          NavigationDestination(
            icon: const Icon(Icons.call_outlined),
            selectedIcon: const Icon(Icons.call),
            label: _tabLabel(1, lang),
          ),
          NavigationDestination(
            icon: const Icon(Icons.wifi_tethering),
            selectedIcon: const Icon(Icons.wifi_tethering),
            label: _tabLabel(2, lang),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: _tabLabel(3, lang),
          ),
        ],
      ),
    );
  }
}

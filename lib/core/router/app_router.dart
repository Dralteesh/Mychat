import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/calls/call_history_screen.dart';
import '../../features/calls/call_screen.dart';
import '../../features/connectivity/connection_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/chats/chat_screen.dart';
import '../../features/chats/chats_screen.dart';
import '../../features/chats/new_chat_screen.dart';
import '../../features/groups/group_info_screen.dart';
import '../../features/groups/new_group_screen.dart';
import '../../features/onboarding/onboarding_controller.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/profile/edit_profile_screen.dart';
import '../../features/profile/profile_done_controller.dart';
import '../../features/profile/profile_setup_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../l10n/gen/app_localizations.dart';
import '../providers.dart';
import 'main_shell.dart';
import 'redirect_logic.dart';
import 'routes.dart';

/// شاشة مؤقتة حتى تُبنى الشاشات الحقيقية (المراحل 2 وما بعدها).
class _Placeholder extends StatelessWidget {
  const _Placeholder(this.title);
  final String Function(AppLocalizations) title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title(l10n))),
      body: Center(child: Text(l10n.comingSoon)),
    );
  }
}

GoRoute _r(String path, String Function(AppLocalizations) title) =>
    GoRoute(path: path, builder: (_, __) => _Placeholder(title));

/// يربط تغيّر الحالة بإعادة تقييم redirect.
class _RouterRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh();
  ref.listen(onboardingDoneProvider, (_, __) => refresh.ping());
  ref.listen(authUidProvider, (_, __) => refresh.ping());
  ref.listen(profileDoneProvider, (_, __) => refresh.ping());
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Routes.chats,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authUidProvider);
      final uid = auth.valueOrNull;
      return computeRedirect(
        location: state.uri.path,
        onboardingDone: ref.read(onboardingDoneProvider),
        firebaseReady: ref.read(firebaseReadyProvider),
        authLoading: auth.isLoading && !auth.hasValue,
        uid: uid,
        profileDone: uid != null && ref.read(profileDoneProvider).contains(uid),
      );
    },
    routes: [
      GoRoute(path: Routes.onboarding, builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: Routes.login, builder: (_, __) => const LoginScreen()),
      GoRoute(path: Routes.profileSetup, builder: (_, __) => const ProfileSetupScreen()),
      GoRoute(path: Routes.editProfile, builder: (_, __) => const EditProfileScreen()),
      GoRoute(path: Routes.newChat, builder: (_, __) => const NewChatScreen()),
      GoRoute(path: Routes.newGroup, builder: (_, __) => const NewGroupScreen()),
      GoRoute(path: Routes.groupInfo, builder: (_, s) => GroupInfoScreen(groupId: s.pathParameters['id']!)),
      GoRoute(path: Routes.chat, builder: (_, s) => ChatScreen(conversationId: s.pathParameters['id']!)),
      _r(Routes.groups, (l) => l.chats),
      GoRoute(path: Routes.call, builder: (_, __) => const CallScreen()),
      // التبويبات الأربعة داخل هيكل بشريط تنقل سفلي.
      ShellRoute(
        builder: (_, state, child) => MainShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: Routes.chats, builder: (_, __) => const ChatsScreen()),
          GoRoute(path: Routes.callHistory, builder: (_, __) => const CallHistoryScreen()),
          GoRoute(path: Routes.connection, builder: (_, __) => const ConnectionScreen()),
          GoRoute(path: Routes.settings, builder: (_, __) => const SettingsScreen()),
        ],
      ),
    ],
  );
});

class Routes {
  const Routes._();

  static const onboarding = '/onboarding';
  static const login = '/login';
  static const profileSetup = '/profile-setup';
  static const chats = '/chats';
  static const newChat = '/new-chat';
  static const chat = '/chat/:id';
  static String chatOf(String id) => '/chat/$id';
  static const groups = '/groups';
  static const settings = '/settings';
  static const connection = '/connection';
}

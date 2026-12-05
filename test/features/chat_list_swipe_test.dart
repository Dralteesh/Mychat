import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/connection_status.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/features/chats/chat_providers.dart';
import 'package:mychat/features/chats/chats_screen.dart';
import 'package:mychat/features/chats/draft_providers.dart';
import 'package:mychat/features/connectivity/connection_status_provider.dart';
import 'package:mychat/l10n/gen/app_localizations.dart';

import '../helpers/fakes.dart';

class _RecordingStore extends FakeChatLocalStore {
  final deleted = <String>[];
  @override
  Future<void> deleteConversation(String id) async => deleted.add(id);
}

Widget _app(_RecordingStore store, List<Conversation> convs) => ProviderScope(
      overrides: [
        chatLocalStoreProvider.overrideWithValue(store),
        conversationsProvider.overrideWith((ref) => Stream.value(convs)),
        draftsProvider.overrideWith((ref) => Stream.value(const <String, String>{})),
        myUidProvider.overrideWithValue('a'),
        userProvider.overrideWith((ref, uid) => Stream<AppUser?>.value(null)),
        connectionStatusProvider.overrideWithValue(ConnectionStatus.online),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: ChatsScreen(),
      ),
    );

// SnackBar يحوي Dismissible داخليًا، فلا نبحث بالنوع بل بمفتاح عنصر المحادثة.
const _convKey = ValueKey('conv-a_b');

const _direct = Conversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);

void main() {
  testWidgets('السحب يخفي المحادثة ثم تُحذف بعد انتهاء مهلة التراجع', (tester) async {
    final store = _RecordingStore();
    await tester.pumpWidget(_app(store, const [_direct]));
    await tester.pumpAndSettle();
    expect(find.byKey(_convKey), findsOneWidget);

    await tester.drag(find.byKey(_convKey), const Offset(-800, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(_convKey), findsNothing);
    expect(find.text('Chat deleted from this device'), findsOneWidget);
    expect(store.deleted, isEmpty);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(store.deleted, ['a_b']);
  });

  testWidgets('«تراجع» لا يحذف شيئًا', (tester) async {
    final store = _RecordingStore();
    await tester.pumpWidget(_app(store, const [_direct]));
    await tester.pumpAndSettle();

    await tester.drag(find.byKey(_convKey), const Offset(-800, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(store.deleted, isEmpty);
    expect(find.byKey(_convKey), findsOneWidget);
  });

  testWidgets('المجموعات لا تُحذف بالسحب', (tester) async {
    final store = _RecordingStore();
    const group = Conversation(id: 'g1', kind: ConversationKind.group, memberIds: ['a', 'b', 'c'], title: 'Team');
    await tester.pumpWidget(_app(store, const [group]));
    await tester.pumpAndSettle();
    expect(find.byType(Dismissible), findsNothing);
  });
}

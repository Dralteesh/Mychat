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

class _Store extends FakeChatLocalStore {
  final pinCalls = <String, bool>{};
  final archiveCalls = <String, bool>{};
  @override
  Future<void> setPinned(String id, bool pinned, {DateTime? at}) async => pinCalls[id] = pinned;
  @override
  Future<void> setArchived(String id, bool archived) async => archiveCalls[id] = archived;
}

Conversation conv(String id, {DateTime? pinned, bool archived = false}) =>
    Conversation(id: id, kind: ConversationKind.group, memberIds: const ['a', 'b'], title: 'Chat $id', pinnedAt: pinned, isArchived: archived);

Widget _app(_Store store, List<Conversation> convs) => ProviderScope(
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

void main() {
  testWidgets('ضغط مطوّل ثم «Pin» يثبّت المحادثة', (tester) async {
    final store = _Store();
    await tester.pumpWidget(_app(store, [conv('1')]));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Chat 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(store.pinCalls, {'1': true});
  });

  testWidgets('حد التثبيت: الرابعة ترفض وتعرض رسالة ولا تستدعي التخزين', (tester) async {
    final store = _Store();
    final t = DateTime(2026, 1, 1);
    await tester.pumpWidget(_app(store, [conv('1', pinned: t), conv('2', pinned: t), conv('3', pinned: t), conv('4')]));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Chat 4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(find.text('You can pin up to 3 chats'), findsOneWidget);
    expect(store.pinCalls, isEmpty);
  });

  testWidgets('الأرشفة تستدعي التخزين وتعرض «Undo» الذي يعيدها', (tester) async {
    final store = _Store();
    await tester.pumpWidget(_app(store, [conv('1')]));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Chat 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(store.archiveCalls['1'], isTrue);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.archiveCalls['1'], isFalse);
  });

  testWidgets('المؤرشفة تظهر في «Archived (n)» وليس في الرئيسية', (tester) async {
    final store = _Store();
    await tester.pumpWidget(_app(store, [conv('1'), conv('2', archived: true)]));
    await tester.pumpAndSettle();
    expect(find.text('Chat 1'), findsOneWidget);
    expect(find.text('Chat 2'), findsNothing);
    expect(find.text('Archived (1)'), findsOneWidget);

    await tester.tap(find.text('Archived (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Chat 2'), findsOneWidget);
    expect(find.text('Chat 1'), findsNothing);
    expect(find.text('Archived'), findsOneWidget); // عنوان الشريط
  });
}

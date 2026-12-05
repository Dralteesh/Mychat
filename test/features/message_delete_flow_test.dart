import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/features/chats/message_actions.dart';

final _m = Message(
  id: 'm1',
  conversationId: 'c1',
  senderId: 'u1',
  type: MessageType.text,
  createdAt: DateTime(2026, 12, 5, 10, 30),
  body: 'مرحبا',
);

void main() {
  int deletes = 0;

  Widget host() => MaterialApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showMessageActions(ctx, message: _m, onReply: () {}, onDelete: () async => deletes++),
              child: const Text('open'),
            ),
          ),
        ),
      );

  setUp(() => deletes = 0);

  testWidgets('الحذف يتطلب تأكيدًا ثم ينفَّذ مرة واحدة', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete for me'));
    await tester.pumpAndSettle();
    expect(find.text('Delete message?'), findsOneWidget);
    expect(deletes, 0);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deletes, 1);
  });

  testWidgets('إلغاء التأكيد لا يحذف', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete for me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(deletes, 0);
  });

  testWidgets('بلا onDelete لا يظهر خيار الحذف', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(onPressed: () => showMessageActions(ctx, message: _m, onReply: () {}), child: const Text('open')),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Delete for me'), findsNothing);
  });
}

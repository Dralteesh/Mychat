import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/features/chats/message_actions.dart';

Message msg({
  String? body = 'مرحبا',
  MessageType type = MessageType.text,
  MessageStatus status = MessageStatus.read,
  Transport transport = Transport.internet,
  DateTime? sentAt,
  DateTime? deliveredAt,
  DateTime? readAt,
  int hops = 0,
}) =>
    Message(
      id: 'm1',
      conversationId: 'c1',
      senderId: 'u1',
      type: type,
      createdAt: DateTime(2026, 12, 5, 10, 30),
      body: body,
      status: status,
      transport: transport,
      sentAt: sentAt,
      deliveredAt: deliveredAt,
      readAt: readAt,
      hopCount: hops,
    );

void main() {
  group('availableActions', () {
    test('نص عادي: رد ونسخ ومعلومات', () {
      expect(availableActions(msg()), [MessageAction.reply, MessageAction.copy, MessageAction.info]);
    });
    test('بلا نص (صورة بلا تعليق): لا نسخ', () {
      expect(availableActions(msg(body: '', type: MessageType.image)), [MessageAction.reply, MessageAction.info]);
      expect(availableActions(msg(body: null)), [MessageAction.reply, MessageAction.info]);
    });
    test('الحذف يظهر آخرًا فقط عند توفيره', () {
      expect(availableActions(msg(), canDelete: true), [MessageAction.reply, MessageAction.copy, MessageAction.info, MessageAction.delete]);
      expect(availableActions(msg()), isNot(contains(MessageAction.delete)));
    });
    test('سجل المكالمة بلا إجراءات حتى مع canDelete', () {
      expect(availableActions(msg(type: MessageType.call), canDelete: true), isEmpty);
    });
    test('سجل مكالمة: لا إجراءات', () {
      expect(availableActions(msg(type: MessageType.call)), isEmpty);
    });
  });

  group('messageInfoRows', () {
    test('الحقول الأساسية فقط عند غياب الأوقات', () {
      final rows = messageInfoRows(msg(status: MessageStatus.pending), languageCode: 'en');
      expect(rows.map((r) => r.$1), ['Status', 'Via', 'Created']);
      expect(rows.first.$2, 'Pending');
      expect(rows[1].$2, 'Internet');
    });
    test('تظهر الأوقات المتوفرة والقفزات عند Mesh', () {
      final rows = messageInfoRows(
        msg(
          transport: Transport.mesh,
          hops: 2,
          sentAt: DateTime(2026, 12, 5, 10, 31),
          deliveredAt: DateTime(2026, 12, 5, 10, 32),
          readAt: DateTime(2026, 12, 5, 10, 33),
        ),
        languageCode: 'en',
      );
      expect(rows.map((r) => r.$1), ['Status', 'Via', 'Created', 'Sent', 'Delivered', 'Read', 'Hops']);
      expect(rows.last.$2, '2');
      expect(rows[1].$2, 'Mesh');
    });
    test('العربية', () {
      final rows = messageInfoRows(msg(status: MessageStatus.failed, transport: Transport.nearby), languageCode: 'ar');
      expect(rows.first, ('الحالة', 'فشل الإرسال'));
      expect(rows[1], ('عبر', 'اتصال قريب'));
    });
  });

  group('showMessageActions', () {
    Widget host(Message m, VoidCallback onReply) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showMessageActions(ctx, message: m, onReply: onReply),
                child: const Text('افتح'),
              ),
            ),
          ),
        );

    testWidgets('رد يستدعي onReply', (tester) async {
      var replies = 0;
      await tester.pumpWidget(host(msg(), () => replies++));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      expect(replies, 1);
    });

    testWidgets('نسخ يضع النص في الحافظة ويُظهر تأكيدًا', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpWidget(host(msg(body: 'نص للنسخ'), () {}));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copied, 'نص للنسخ');
      expect(find.text('Copied'), findsOneWidget);
    });

    testWidgets('معلومات تفتح ورقة بالحالة', (tester) async {
      await tester.pumpWidget(host(msg(status: MessageStatus.delivered), () {}));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Message info'));
      await tester.pumpAndSettle();
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
    });

    testWidgets('سجل المكالمة: لا تظهر قائمة', (tester) async {
      await tester.pumpWidget(host(msg(type: MessageType.call), () {}));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      expect(find.text('Reply'), findsNothing);
    });
  });
}

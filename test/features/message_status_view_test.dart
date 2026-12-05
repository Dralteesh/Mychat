import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/features/chats/chat_format.dart';

void main() {
  group('MessageStatusStrings', () {
    test('كل حالة لها نص عربي وإنجليزي', () {
      for (final s in MessageStatus.values) {
        expect(MessageStatusStrings.of('ar').status(s), isNotEmpty);
        expect(MessageStatusStrings.of('en').status(s), isNotEmpty);
      }
    });

    test('الناقل يُذكر للقريب وMesh فقط', () {
      final en = MessageStatusStrings.of('en');
      expect(en.label(MessageStatus.sent, Transport.internet), 'Sent');
      expect(en.label(MessageStatus.sent, Transport.nearby), contains('nearby'));
      expect(en.label(MessageStatus.delivered, Transport.mesh), contains('mesh'));
    });
  });

  group('StatusTicks', () {
    Widget host(MessageStatus s, Transport t) => MaterialApp(
          locale: const Locale('en'),
          home: Scaffold(body: StatusTicks(s, transport: t)),
        );

    testWidgets('تسمية Semantics للقارئ الصوتي', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(MessageStatus.failed, Transport.internet));
      expect(find.bySemanticsLabel('Failed to send'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('رمز الناقل يظهر للقريب ولا يظهر للإنترنت', (tester) async {
      await tester.pumpWidget(host(MessageStatus.sent, Transport.nearby));
      expect(find.byIcon(Icons.wifi_tethering), findsOneWidget);
      await tester.pumpWidget(host(MessageStatus.sent, Transport.internet));
      expect(find.byIcon(Icons.wifi_tethering), findsNothing);
    });
  });
}

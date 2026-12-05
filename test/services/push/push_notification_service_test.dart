import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/push/push_event_source.dart';
import 'package:mychat/services/push/push_notification_service.dart';

class FakeEvents implements PushEventSource {
  final foreground = StreamController<Map<String, dynamic>>.broadcast();
  final opened = StreamController<Map<String, dynamic>>.broadcast();
  Map<String, dynamic>? initial;
  var initialAsked = 0;

  @override
  Stream<Map<String, dynamic>> get onForeground => foreground.stream;

  @override
  Stream<Map<String, dynamic>> get onOpened => opened.stream;

  @override
  Future<Map<String, dynamic>?> initialMessage() async {
    initialAsked++;
    return initial;
  }
}

void main() {
  late FakeEvents events;
  late List<PushNotice> notices;
  late List<String> opened;
  String? active;

  PushNotificationService make() => PushNotificationService(
        events: events,
        isActiveConversation: (id) => id == active,
        onNotice: notices.add,
        onOpen: opened.add,
      );

  setUp(() {
    events = FakeEvents();
    notices = [];
    opened = [];
    active = null;
  });

  Map<String, dynamic> msg(String id) => {'type': 'message', 'conversationId': id};

  test('foreground: شريط داخلي للمحادثة غير المفتوحة', () async {
    final s = make();
    await s.start();
    events.foreground.add(msg('a_b'));
    await pumpEventQueue();
    expect(notices, [const PushNotice('a_b')]);
    expect(opened, isEmpty);
    await s.dispose();
  });

  test('foreground: لا شريط للمحادثة المفتوحة حاليًا', () async {
    active = 'a_b';
    final s = make();
    await s.start();
    events.foreground.add(msg('a_b'));
    events.foreground.add(msg('c_d'));
    await pumpEventQueue();
    expect(notices, [const PushNotice('c_d')]);
    await s.dispose();
  });

  test('بيانات غير صالحة تُتجاهل في كل المسارات', () async {
    events.initial = {'conversationId': '../x'};
    final s = make();
    await s.start();
    events.foreground.add({'conversationId': 'a/b'});
    events.opened.add({'type': 'call', 'conversationId': 'a_b'});
    await pumpEventQueue();
    expect(notices, isEmpty);
    expect(opened, isEmpty);
    await s.dispose();
  });

  test('الضغط على الإشعار (خلفية) يفتح المحادثة', () async {
    final s = make();
    await s.start();
    events.opened.add(msg('a_b'));
    await pumpEventQueue();
    expect(opened, ['a_b']);
    await s.dispose();
  });

  test('التطبيق مغلق: الإشعار الأولي يفتح المحادثة مرة واحدة فقط', () async {
    events.initial = msg('boot_chat');
    final s = make();
    await s.start();
    await s.start();
    expect(opened, ['boot_chat']);
    expect(events.initialAsked, 1);
    await s.dispose();
  });

  test('بعد dispose لا استجابة لأي حدث', () async {
    final s = make();
    await s.start();
    await s.dispose();
    events.foreground.add(msg('a_b'));
    events.opened.add(msg('a_b'));
    await pumpEventQueue();
    expect(notices, isEmpty);
    expect(opened, isEmpty);
  });
}

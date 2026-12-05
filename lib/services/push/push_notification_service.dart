import 'dart:async';

import 'package:equatable/equatable.dart';

import 'push_event_source.dart';
import 'push_payload.dart';

/// إشعار داخل التطبيق (والتطبيق مفتوح).
class PushNotice extends Equatable {
  const PushNotice(this.conversationId);

  final String conversationId;

  @override
  List<Object?> get props => [conversationId];
}

/// يحوّل أحداث الإشعارات إلى: شريط داخلي (foreground) وفتح محادثة (الضغط على الإشعار).
class PushNotificationService {
  PushNotificationService({
    required PushEventSource events,
    required bool Function(String conversationId) isActiveConversation,
    required void Function(PushNotice notice) onNotice,
    required void Function(String conversationId) onOpen,
  })  : _events = events,
        _isActive = isActiveConversation,
        _onNotice = onNotice,
        _onOpen = onOpen;

  final PushEventSource _events;
  final bool Function(String) _isActive;
  final void Function(PushNotice) _onNotice;
  final void Function(String) _onOpen;

  final _subs = <StreamSubscription<Map<String, dynamic>>>[];
  bool _started = false;
  bool _disposed = false;

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    _subs
      ..add(_events.onForeground.listen(_foreground))
      ..add(_events.onOpened.listen(_opened));
    final initial = await _events.initialMessage();
    if (initial != null && !_disposed) _opened(initial);
  }

  void _foreground(Map<String, dynamic> data) {
    final p = PushPayload.parse(data);
    if (p == null || _isActive(p.conversationId)) return; // المحادثة مفتوحة أصلًا
    _onNotice(PushNotice(p.conversationId));
  }

  void _opened(Map<String, dynamic> data) {
    final p = PushPayload.parse(data);
    if (p != null) _onOpen(p.conversationId);
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }
}

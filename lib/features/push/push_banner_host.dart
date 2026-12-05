import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../services/push/push_notification_service.dart';
import 'push_providers.dart';

/// يعرض شريطًا علويًا عابرًا عند وصول رسالة جديدة والتطبيق مفتوح. الضغط عليه يفتح المحادثة.
/// المحتوى عام ("رسالة جديدة") لأن الرسائل مشفّرة ولا يعرف الإشعار نصها.
class PushBannerHost extends ConsumerStatefulWidget {
  const PushBannerHost({super.key, required this.child});

  final Widget child;

  static const visibleFor = Duration(seconds: 4);

  @override
  ConsumerState<PushBannerHost> createState() => _PushBannerHostState();
}

class _PushBannerHostState extends ConsumerState<PushBannerHost> {
  PushNotice? _shown;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _hide() {
    _timer?.cancel();
    if (mounted) setState(() => _shown = null);
  }

  void _open(String conversationId) {
    _hide();
    ref.read(pushOpenConversationProvider)(conversationId);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PushNotice?>(pushNoticeProvider, (prev, next) {
      if (next == null) return;
      setState(() => _shown = next);
      _timer?.cancel();
      _timer = Timer(PushBannerHost.visibleFor, _hide);
      // يُصفَّر ليظهر الإشعار التالي حتى لو كان لنفس المحادثة.
      ref.read(pushNoticeProvider.notifier).state = null;
    });

    final shown = _shown;
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        widget.child,
        if (shown != null)
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Material(
                  elevation: 6,
                  color: scheme.inverseSurface,
                  borderRadius: BorderRadius.circular(12),
                  child: ListTile(
                    leading: Icon(Icons.chat_bubble_outline, color: scheme.onInverseSurface),
                    title: Text(l.pushNewMessage, style: TextStyle(color: scheme.onInverseSurface)),
                    onTap: () => _open(shown.conversationId),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

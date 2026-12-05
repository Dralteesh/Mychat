import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/calls/call_controller.dart';
import '../../services/calls/call_state_machine.dart';
import '../chats/chat_providers.dart';
import '../chats/chats_screen.dart' show peerLabel;
import 'call_providers.dart';
import 'call_video_layer.dart';
import 'call_view.dart';

/// شاشة المكالمة: تربط [CallView] بالمتحكم. تُغلق نفسها بعد انتهاء المكالمة بثانية ونصف.
class CallScreen extends ConsumerWidget {
  const CallScreen({super.key});

  static const _leaveDelay = Duration(milliseconds: 1500);

  void _leaveWhenEnded(BuildContext context, CallController? controller) {
    Future<void>.delayed(_leaveDelay, () {
      // الاستدعاء المتكرر آمن: بعد أول إعادة تعيين تصبح المرحلة idle فلا يُغلق مرتين.
      if (controller == null || controller.snapshot.phase != CallPhase.ended) return;
      controller.acknowledgeEnded();
      if (!context.mounted) return;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(Routes.chats);
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final controller = ref.watch(callControllerProvider);
    if (controller == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(l.comingSoon)));
    }

    ref.listen<AsyncValue<CallSnapshot>>(callSnapshotProvider, (_, next) {
      if (next.valueOrNull?.phase == CallPhase.ended) _leaveWhenEnded(context, controller);
    });

    final snap = ref.watch(callSnapshotProvider).valueOrNull ?? controller.snapshot;
    ref.watch(callVideoChangesProvider); // إعادة البناء عند تبديل الكاميرا
    final videoSource = ref.watch(callVideoSourceProvider);
    final me = ref.watch(myUidProvider) ?? '';
    final session = snap.session;
    final peerId = session == null ? null : (session.callerId == me ? session.calleeId : session.callerId);
    final name = peerId == null ? '…' : peerLabel(ref.watch(userProvider(peerId)));

    // أثناء المكالمة لا يُسمح بالرجوع؛ الخروج بالإنهاء أو الرفض.
    final canLeave = snap.phase == CallPhase.idle || snap.phase == CallPhase.ended;
    return PopScope(
      canPop: canLeave,
      child: CallView(
        snapshot: snap,
        peerName: name,
        onHangup: () => unawaited(controller.hangup()),
        onToggleMute: () => unawaited(controller.setMuted(!snap.muted)),
        onAccept: () => unawaited(controller.accept()),
        onReject: () => unawaited(controller.reject()),
        video: videoSource == null ? null : CallVideoLayer(source: videoSource),
        cameraOn: videoSource?.cameraOn ?? true,
        onToggleCamera: videoSource == null ? null : () => unawaited(videoSource.setCameraEnabled(!videoSource.cameraOn)),
        onSwitchCamera: videoSource == null ? null : () => unawaited(videoSource.switchCamera()),
      ),
    );
  }
}

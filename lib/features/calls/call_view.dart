import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../services/calls/call_controller.dart';
import '../../services/calls/call_state_machine.dart';
import '../../domain/entities/call.dart';
import 'call_view_model.dart';

/// واجهة المكالمة (صادرة/واردة/جارية) فوق [CallSnapshot]. بلا اعتماد على المزوّدات:
/// الربط بالمتحكم يتم في الدفعة التالية، فتبقى الشاشة قابلة لإعادة الاستخدام.
class CallView extends StatefulWidget {
  const CallView({
    super.key,
    required this.snapshot,
    required this.peerName,
    required this.onHangup,
    required this.onToggleMute,
    this.onAccept,
    this.onReject,
    this.video,
    this.cameraOn = true,
    this.onToggleCamera,
    this.onSwitchCamera,
  });

  final CallSnapshot snapshot;
  final String peerName;
  final VoidCallback onHangup;
  final VoidCallback onToggleMute;

  /// تُستخدم أثناء الرنين الوارد فقط.
  final VoidCallback? onAccept;
  final VoidCallback? onReject;

  /// طبقة الفيديو (تُعرض في مكالمة الفيديو أثناء الربط والاتصال فقط).
  final Widget? video;
  final bool cameraOn;
  final VoidCallback? onToggleCamera;
  final VoidCallback? onSwitchCamera;

  @override
  State<CallView> createState() => _CallViewState();
}

class _CallViewState extends State<CallView> {
  Timer? _ticker;
  DateTime? _connectedAt;
  DateTime? _endedAt;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(CallView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _sync() {
    final phase = widget.snapshot.phase;
    if (phase == CallPhase.connected) {
      _connectedAt ??= DateTime.now();
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
      if (_connectedAt != null) _endedAt ??= DateTime.now();
    }
  }

  String _label(AppLocalizations l, CallStatusLabel s) => switch (s) {
        CallStatusLabel.calling => l.callCalling,
        CallStatusLabel.incomingAudio => l.callIncomingAudio,
        CallStatusLabel.incomingVideo => l.callIncomingVideo,
        CallStatusLabel.connecting => l.callConnecting,
        CallStatusLabel.connected => l.callConnected,
        CallStatusLabel.reconnecting => l.callReconnecting,
        CallStatusLabel.ended => l.callEnded,
        CallStatusLabel.declined => l.callDeclined,
        CallStatusLabel.noAnswer => l.callNoAnswer,
        CallStatusLabel.failed => l.callFailed,
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final snap = widget.snapshot;
    final video = snap.session?.type == CallType.video;
    final label = callStatusLabel(snap.phase, snap.reason, video: video, reconnecting: snap.reconnecting);

    final connectedAt = _connectedAt;
    final showTimer = connectedAt != null &&
        (snap.phase == CallPhase.connected || snap.phase == CallPhase.ended);
    final elapsed = showTimer ? (_endedAt ?? DateTime.now()).difference(connectedAt) : Duration.zero;
    final statusText = showTimer && snap.phase == CallPhase.connected && label == CallStatusLabel.connected
        ? formatCallDuration(elapsed)
        : _label(l, label) + (showTimer ? ' · ${formatCallDuration(elapsed)}' : '');

    final name = widget.peerName.trim();
    final initial = name.isEmpty ? '?' : name.characters.first;

    final showVideo = widget.video != null &&
        video &&
        (snap.phase == CallPhase.connecting || snap.phase == CallPhase.connected);
    if (showVideo) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            widget.video!,
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(name.isEmpty ? '…' : name,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white)),
                            Text(statusText,
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white70)),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    _controls(l, scheme, snap, withVideo: true),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(flex: 2),
              CircleAvatar(radius: 56, child: Text(initial, style: const TextStyle(fontSize: 40))),
              const SizedBox(height: 20),
              Text(name.isEmpty ? '…' : name, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(statusText, style: Theme.of(context).textTheme.titleMedium),
              const Spacer(flex: 3),
              _controls(l, scheme, snap),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(AppLocalizations l, ColorScheme scheme, CallSnapshot snap, {bool withVideo = false}) {
    if (snap.phase == CallPhase.ended || snap.phase == CallPhase.idle) {
      return const SizedBox(height: 64);
    }
    if (snap.phase == CallPhase.incomingRinging) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _RoundButton(
            tooltip: l.callReject,
            icon: Icons.call_end,
            background: scheme.error,
            foreground: scheme.onError,
            onPressed: widget.onReject,
          ),
          _RoundButton(
            tooltip: l.callAccept,
            icon: Icons.call,
            background: Colors.green,
            foreground: Colors.white,
            onPressed: widget.onAccept,
          ),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _RoundButton(
          tooltip: snap.muted ? l.callUnmute : l.callMute,
          icon: snap.muted ? Icons.mic_off : Icons.mic,
          background: snap.muted ? scheme.primary : scheme.surfaceContainerHighest,
          foreground: snap.muted ? scheme.onPrimary : scheme.onSurface,
          onPressed: widget.onToggleMute,
        ),
        if (withVideo) ...[
          _RoundButton(
            tooltip: widget.cameraOn ? l.callCameraOff : l.callCameraOn,
            icon: widget.cameraOn ? Icons.videocam : Icons.videocam_off,
            background: widget.cameraOn ? scheme.surfaceContainerHighest : scheme.primary,
            foreground: widget.cameraOn ? scheme.onSurface : scheme.onPrimary,
            onPressed: widget.onToggleCamera,
          ),
          _RoundButton(
            tooltip: l.callSwitchCamera,
            icon: Icons.cameraswitch,
            background: scheme.surfaceContainerHighest,
            foreground: scheme.onSurface,
            onPressed: widget.cameraOn ? widget.onSwitchCamera : null,
          ),
        ],
        _RoundButton(
          tooltip: l.callHangup,
          icon: Icons.call_end,
          background: scheme.error,
          foreground: scheme.onError,
          onPressed: widget.onHangup,
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      tooltip: tooltip,
      iconSize: 32,
      padding: const EdgeInsets.all(18),
      style: IconButton.styleFrom(backgroundColor: background, foregroundColor: foreground),
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }
}

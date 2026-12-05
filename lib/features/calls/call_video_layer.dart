import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../services/calls/call_video_source.dart';

/// طبقة الفيديو: فيديو الطرف الآخر بملء الشاشة وكاميرتي مصغّرة في الزاوية.
/// تملك عارضتَي RTCVideoRenderer وتفصلهما عن المجاري عند زوالها.
class CallVideoLayer extends StatefulWidget {
  const CallVideoLayer({super.key, required this.source});

  final CallVideoSource source;

  @override
  State<CallVideoLayer> createState() => _CallVideoLayerState();
}

class _CallVideoLayerState extends State<CallVideoLayer> {
  final _local = RTCVideoRenderer();
  final _remote = RTCVideoRenderer();
  StreamSubscription<void>? _sub;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    await _local.initialize();
    await _remote.initialize();
    if (!mounted) return;
    _sub = widget.source.streamsChanged.listen((_) => _attach());
    _attach();
    setState(() => _ready = true);
  }

  void _attach() {
    if (!mounted) return;
    _local.srcObject = widget.source.localStream;
    _remote.srcObject = widget.source.remoteStream;
    setState(() {});
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _local.srcObject = null;
    _remote.srcObject = null;
    unawaited(_local.dispose());
    unawaited(_remote.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const ColoredBox(color: Colors.black);
    final showLocal = widget.source.localStream != null && widget.source.cameraOn;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        if (widget.source.remoteStream != null)
          RTCVideoView(_remote, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
        if (showLocal)
          PositionedDirectional(
            end: 16,
            bottom: 160,
            width: 108,
            height: 144,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: RTCVideoView(
                _local,
                mirror: true,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            ),
          ),
      ],
    );
  }
}

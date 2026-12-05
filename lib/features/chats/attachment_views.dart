import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/widgets/ui_strings.dart';
import '../../domain/entities/attachment.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/media_rules.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/media/media_downloader.dart';
import 'chat_providers.dart';

/// يعرض مرفق رسالة بحسب نوعه.
class AttachmentView extends StatelessWidget {
  const AttachmentView({super.key, required this.attachment});

  final Attachment attachment;

  @override
  Widget build(BuildContext context) {
    switch (attachment.type) {
      case MessageType.image:
        return _ImageAttachment(attachment);
      case MessageType.video:
        return _VideoAttachment(attachment);
      case MessageType.audio:
        return _AudioAttachment(attachment);
      case MessageType.file:
        return _FileAttachment(attachment);
      case MessageType.location:
        return _LocationAttachment(attachment);
      case MessageType.text:
      case MessageType.call:
        return const SizedBox.shrink();
    }
  }
}

typedef _LocalBuilder = Widget Function(BuildContext context, String? path, bool loading, bool unavailable, VoidCallback download);

/// يوفّر مسار الملف المحلي للمرفق، وينزّله (ويفك تشفيره) تلقائيًا أو عند الطلب.
class _LocalMedia extends ConsumerStatefulWidget {
  const _LocalMedia({required this.attachment, required this.autoDownload, required this.builder});

  final Attachment attachment;
  final bool autoDownload;
  final _LocalBuilder builder;

  @override
  ConsumerState<_LocalMedia> createState() => _LocalMediaState();
}

class _LocalMediaState extends ConsumerState<_LocalMedia> {
  String? _path;
  bool _loading = false;
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    _path = _existing();
    if (_path == null && widget.autoDownload) _download();
  }

  @override
  void didUpdateWidget(covariant _LocalMedia old) {
    super.didUpdateWidget(old);
    _path ??= _existing();
  }

  String? _existing() {
    final p = widget.attachment.localPath;
    return (p != null && File(p).existsSync()) ? p : null;
  }

  Future<void> _download() async {
    final dl = ref.read(mediaDownloaderProvider);
    if (dl == null || _loading) return;
    setState(() {
      _loading = true;
      _unavailable = false;
    });
    try {
      final path = await dl.ensureLocal(widget.attachment);
      if (!mounted) return;
      setState(() {
        _path = path;
        _loading = false;
      });
    } on MediaUnavailable {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _unavailable = true;
      });
    } catch (_) {
      // فشل مؤقت (شبكة): يبقى زر التنزيل متاحًا.
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _path, _loading, _unavailable, _download);
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.loading, required this.unavailable, required this.onDownload, this.icon = Icons.download});

  final bool loading;
  final bool unavailable;
  final VoidCallback onDownload;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: loading
          ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3))
          : unavailable
              ? Text(l.mediaUnavailable, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall)
              : IconButton(tooltip: l.tapToDownload, icon: Icon(icon), onPressed: onDownload),
    );
  }
}

// ── الصور ──

class _ImageAttachment extends StatelessWidget {
  const _ImageAttachment(this.a);

  final Attachment a;

  @override
  Widget build(BuildContext context) {
    final w = a.width;
    final h = a.height;
    final ratio = (w != null && h != null && h > 0) ? (w / h).clamp(0.6, 1.8).toDouble() : 4 / 3;
    return _LocalMedia(
      attachment: a,
      autoDownload: true,
      builder: (ctx, path, loading, unavailable, download) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 220,
          child: AspectRatio(
            aspectRatio: ratio,
            child: path == null
                ? _Placeholder(loading: loading, unavailable: unavailable, onDownload: download)
                : GestureDetector(
                    onTap: () => Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => _FullImage(path))),
                    child: Image.file(File(path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
                  ),
          ),
        ),
      ),
    );
  }
}

class _FullImage extends StatelessWidget {
  const _FullImage(this.path);

  final String path;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(child: InteractiveViewer(child: Image.file(File(path)))),
      );
}

// ── الفيديو ──

class _VideoAttachment extends StatelessWidget {
  const _VideoAttachment(this.a);

  final Attachment a;

  @override
  Widget build(BuildContext context) {
    return _LocalMedia(
      attachment: a,
      autoDownload: false,
      builder: (ctx, path, loading, unavailable, download) {
        if (path == null) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 220,
              height: 124,
              child: _Placeholder(loading: loading, unavailable: unavailable, onDownload: download, icon: Icons.videocam_outlined),
            ),
          );
        }
        return GestureDetector(
          onTap: () => Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => _VideoScreen(path))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 220,
              height: 124,
              color: Colors.black87,
              alignment: Alignment.center,
              child: const Icon(Icons.play_circle_outline, size: 48, color: Colors.white),
            ),
          ),
        );
      },
    );
  }
}

class _VideoScreen extends StatefulWidget {
  const _VideoScreen(this.path);

  final String path;

  @override
  State<_VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<_VideoScreen> {
  late final VideoPlayerController _c = VideoPlayerController.file(File(widget.path));
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await _c.initialize();
      if (!mounted) return;
      setState(() => _ready = true);
      await _c.play();
    } catch (_) {/* يبقى المؤشر */}
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(
          child: _ready
              ? GestureDetector(
                  onTap: () => setState(() => _c.value.isPlaying ? _c.pause() : _c.play()),
                  child: AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
                )
              : const CircularProgressIndicator(),
        ),
      );
}

// ── الصوت ──

class _AudioAttachment extends StatelessWidget {
  const _AudioAttachment(this.a);

  final Attachment a;

  @override
  Widget build(BuildContext context) {
    return _LocalMedia(
      attachment: a,
      autoDownload: false,
      builder: (ctx, path, loading, unavailable, download) =>
          _AudioTile(path: path, loading: loading, unavailable: unavailable, onDownload: download, durationMs: a.durationMs),
    );
  }
}

class _AudioTile extends StatefulWidget {
  const _AudioTile({required this.path, required this.loading, required this.unavailable, required this.onDownload, this.durationMs});

  final String? path;
  final bool loading;
  final bool unavailable;
  final VoidCallback onDownload;
  final int? durationMs;

  @override
  State<_AudioTile> createState() => _AudioTileState();
}

class _AudioTileState extends State<_AudioTile> {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _sub;
  String? _loadedPath;
  bool _playing = false;

  @override
  void dispose() {
    _sub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final path = widget.path;
    if (path == null) {
      widget.onDownload();
      return;
    }
    final player = _player ??= AudioPlayer();
    _sub ??= player.playerStateStream.listen((st) {
      if (!mounted) return;
      final done = st.processingState == ProcessingState.completed;
      setState(() => _playing = st.playing && !done);
      if (done) {
        player.pause();
        player.seek(Duration.zero);
      }
    });
    try {
      if (_loadedPath != path) {
        await player.setFilePath(path);
        _loadedPath = path;
      }
      if (_playing) {
        await player.pause();
      } else {
        await player.play();
      }
    } catch (_) {/* ملف تالف: لا شيء */}
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.bodySmall;
    final label = widget.unavailable
        ? l.mediaUnavailable
        : widget.loading
            ? l.downloading
            : widget.durationMs != null
                ? MediaRules.formatDuration(widget.durationMs!)
                : l.voiceMessage;
    return SizedBox(
      width: 200,
      child: Row(
        children: [
          widget.loading
              ? const SizedBox(width: 40, height: 40, child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 3)))
              : IconButton(
                  tooltip: widget.path == null ? UiStrings.of(context).download : (_playing ? UiStrings.of(context).pause : UiStrings.of(context).play),
                  onPressed: widget.unavailable ? null : _toggle,
                  icon: Icon(widget.path == null ? Icons.download : (_playing ? Icons.pause_circle : Icons.play_circle), size: 32),
                ),
          const SizedBox(width: 4),
          Expanded(child: Text(label, style: style)),
        ],
      ),
    );
  }
}

// ── الملفات ──

class _FileAttachment extends StatelessWidget {
  const _FileAttachment(this.a);

  final Attachment a;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _LocalMedia(
      attachment: a,
      autoDownload: false,
      builder: (ctx, path, loading, unavailable, download) {
        final size = a.sizeBytes == null ? '' : MediaRules.formatSize(a.sizeBytes!);
        return InkWell(
          onTap: unavailable
              ? null
              : () {
                  if (path == null) {
                    download();
                  } else {
                    OpenFilex.open(path);
                  }
                },
          child: SizedBox(
            width: 220,
            child: Row(
              children: [
                loading
                    ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3))
                    : Icon(path == null ? Icons.download : Icons.insert_drive_file_outlined, size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.fileName ?? l.file, maxLines: 2, overflow: TextOverflow.ellipsis),
                      Text(unavailable ? l.mediaUnavailable : size, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ── الموقع ──

class _LocationAttachment extends StatelessWidget {
  const _LocationAttachment(this.a);

  final Attachment a;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lat = a.latitude;
    final lng = a.longitude;
    if (lat == null || lng == null) return Text(l.mediaUnavailable);
    final coords = '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
    return InkWell(
      onTap: () => launchUrl(
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
        mode: LaunchMode.externalApplication,
      ),
      child: SizedBox(
        width: 220,
        child: Row(
          children: [
            const Icon(Icons.location_on_outlined, size: 28),
            const SizedBox(width: 8),
            Expanded(child: Text(coords)),
            IconButton(
              tooltip: l.copyCoordinates,
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: coords));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.coordinatesCopied)));
              },
            ),
          ],
        ),
      ),
    );
  }
}

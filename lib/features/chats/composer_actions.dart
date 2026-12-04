import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/painting.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../domain/entities/message_status.dart';
import '../../domain/media_rules.dart';

class PickedMedia {
  const PickedMedia({required this.path, required this.type, this.name, this.mime, this.width, this.height});

  final String path;
  final MessageType type;
  final String? name;
  final String? mime;
  final int? width;
  final int? height;
}

class LocationUnavailable implements Exception {
  const LocationUnavailable({this.permissionDenied = false});
  final bool permissionDenied;
}

/// أدوات إرفاق الوسائط من الجهاز: المعرض والملفات والموقع.
class ComposerActions {
  final _picker = ImagePicker();

  Future<PickedMedia?> pickImage() async {
    final x = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 2048, imageQuality: 85);
    if (x == null) return null;
    int? w;
    int? h;
    try {
      final Uint8List bytes = await x.readAsBytes();
      final img = await decodeImageFromList(bytes);
      w = img.width;
      h = img.height;
      img.dispose();
    } catch (_) {/* الأبعاد اختيارية */}
    return PickedMedia(
      path: x.path,
      type: MessageType.image,
      name: x.name,
      mime: x.mimeType ?? MediaRules.mimeFromPath(x.path),
      width: w,
      height: h,
    );
  }

  Future<PickedMedia?> pickVideo() async {
    final x = await _picker.pickVideo(source: ImageSource.gallery);
    if (x == null) return null;
    return PickedMedia(
      path: x.path,
      type: MessageType.video,
      name: x.name,
      mime: x.mimeType ?? MediaRules.mimeFromPath(x.path),
    );
  }

  Future<PickedMedia?> pickFile() async {
    final res = await FilePicker.platform.pickFiles();
    final f = res?.files.single;
    final path = f?.path;
    if (f == null || path == null) return null;
    final mime = MediaRules.mimeFromPath(f.name);
    return PickedMedia(path: path, type: MediaRules.typeFromMime(mime), name: f.name, mime: mime);
  }

  Future<({double lat, double lng})> currentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) throw const LocationUnavailable();
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      throw const LocationUnavailable(permissionDenied: true);
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );
      return (lat: pos.latitude, lng: pos.longitude);
    } catch (_) {
      throw const LocationUnavailable();
    }
  }
}

/// تسجيل رسالة صوتية (AAC في حاوية m4a).
class VoiceRecorder {
  final _rec = AudioRecorder();
  final _watch = Stopwatch();

  int get elapsedMs => _watch.elapsedMilliseconds;

  /// يعيد false إن رُفض إذن الميكروفون.
  Future<bool> start() async {
    if (!await _rec.hasPermission()) return false;
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a');
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _watch
      ..reset()
      ..start();
    return true;
  }

  Future<({String path, int durationMs})?> stop() async {
    final path = await _rec.stop();
    _watch.stop();
    if (path == null) return null;
    return (path: path, durationMs: _watch.elapsedMilliseconds);
  }

  Future<void> cancel() async {
    final path = await _rec.stop();
    _watch.stop();
    if (path != null) deleteQuietly(path);
  }

  Future<void> dispose() => _rec.dispose();

  static void deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }
}

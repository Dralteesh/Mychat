import 'package:equatable/equatable.dart';

import 'message_status.dart';

class Attachment extends Equatable {
  const Attachment({
    required this.id,
    required this.messageId,
    required this.type,
    this.localPath,
    this.remoteUrl,
    this.mimeType,
    this.sizeBytes,
    this.durationMs,
    this.width,
    this.height,
    this.latitude,
    this.longitude,
    this.fileKey,
  });

  final String id;
  final String messageId;
  final MessageType type;
  final String? localPath;

  /// رابط Firebase Storage للملف المشفّر.
  final String? remoteUrl;
  final String? mimeType;
  final int? sizeBytes;
  final int? durationMs;
  final int? width;
  final int? height;

  /// للموقع (type == location).
  final double? latitude;
  final double? longitude;

  /// مفتاح فك تشفير الملف (يُرسل داخل الرسالة المشفّرة، لا يُخزَّن على الخادم بصيغة صريحة).
  final String? fileKey;

  @override
  List<Object?> get props => [id, messageId, type, localPath, remoteUrl, mimeType, sizeBytes, durationMs, width, height, latitude, longitude, fileKey];
}

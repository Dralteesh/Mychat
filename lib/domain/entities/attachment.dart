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
    this.fileName,
  });

  final String id;
  final String messageId;
  final MessageType type;
  final String? localPath;

  /// مسار الملف المشفّر في Firebase Storage (وليس رابطًا موقّعًا).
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

  /// الاسم الأصلي للملف (للنوع file).
  final String? fileName;

  Attachment copyWith({String? localPath, String? remoteUrl, String? fileKey}) => Attachment(
        id: id,
        messageId: messageId,
        type: type,
        localPath: localPath ?? this.localPath,
        remoteUrl: remoteUrl ?? this.remoteUrl,
        mimeType: mimeType,
        sizeBytes: sizeBytes,
        durationMs: durationMs,
        width: width,
        height: height,
        latitude: latitude,
        longitude: longitude,
        fileKey: fileKey ?? this.fileKey,
        fileName: fileName,
      );

  @override
  List<Object?> get props => [id, messageId, type, localPath, remoteUrl, mimeType, sizeBytes, durationMs, width, height, latitude, longitude, fileKey, fileName];
}

import 'dart:convert';

import 'attachment.dart';
import 'message_status.dart';

/// محتوى الرسالة غير النصية قبل التشفير (JSON يُشفَّر كله بـcrypto_box).
/// لا يحوي المسار المحلي أبدًا. المفتاح fileKey داخل الرسالة المشفّرة فقط.
class MessagePayload {
  const MessagePayload({this.caption = '', this.attachments = const []});

  static const version = 1;

  final String caption;
  final List<Attachment> attachments;

  String encode() => jsonEncode({
        'v': version,
        'caption': caption,
        'attachments': [for (final a in attachments) _toJson(a)],
      });

  static Map<String, Object?> _toJson(Attachment a) => {
        'id': a.id,
        'type': a.type.name,
        if (a.remoteUrl != null) 'url': a.remoteUrl,
        if (a.fileKey != null) 'key': a.fileKey,
        if (a.fileName != null) 'name': a.fileName,
        if (a.mimeType != null) 'mime': a.mimeType,
        if (a.sizeBytes != null) 'size': a.sizeBytes,
        if (a.durationMs != null) 'dur': a.durationMs,
        if (a.width != null) 'w': a.width,
        if (a.height != null) 'h': a.height,
        if (a.latitude != null) 'lat': a.latitude,
        if (a.longitude != null) 'lng': a.longitude,
      };

  /// يعيد null إن كان النص ليس حمولة صالحة (يُعامل كرسالة تعذّر فكها).
  static MessagePayload? decode(String plaintext, {required String messageId}) {
    try {
      final j = jsonDecode(plaintext);
      if (j is! Map<String, dynamic>) return null;
      if (j['v'] != version) return null;
      final list = (j['attachments'] as List?) ?? const [];
      final atts = <Attachment>[];
      for (final raw in list) {
        if (raw is! Map<String, dynamic>) return null;
        final id = raw['id'];
        if (id is! String || id.isEmpty) return null;
        atts.add(Attachment(
          id: id,
          messageId: messageId,
          type: MessageType.fromName((raw['type'] as String?) ?? 'file'),
          remoteUrl: raw['url'] as String?,
          fileKey: raw['key'] as String?,
          fileName: raw['name'] as String?,
          mimeType: raw['mime'] as String?,
          sizeBytes: (raw['size'] as num?)?.toInt(),
          durationMs: (raw['dur'] as num?)?.toInt(),
          width: (raw['w'] as num?)?.toInt(),
          height: (raw['h'] as num?)?.toInt(),
          latitude: (raw['lat'] as num?)?.toDouble(),
          longitude: (raw['lng'] as num?)?.toDouble(),
        ));
      }
      return MessagePayload(caption: (j['caption'] as String?) ?? '', attachments: atts);
    } catch (_) {
      return null;
    }
  }
}

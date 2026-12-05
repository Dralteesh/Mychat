import 'entities/message_status.dart';

/// قواعد الوسائط (دوال نقية قابلة للاختبار).
class MediaRules {
  const MediaRules._();

  /// الحد الأقصى لحجم المرفق قبل التشفير. الملف يُشفَّر ويُرفع من الذاكرة، فالحد متحفّظ.
  static const maxBytes = 25 * 1024 * 1024;

  static const maxCaptionLength = 1000;

  static const _mimeByExt = <String, String>{
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'heic': 'image/heic',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'mkv': 'video/x-matroska',
    'webm': 'video/webm',
    '3gp': 'video/3gpp',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'mp3': 'audio/mpeg',
    'ogg': 'audio/ogg',
    'opus': 'audio/ogg',
    'wav': 'audio/wav',
    'pdf': 'application/pdf',
    'txt': 'text/plain',
    'zip': 'application/zip',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  };

  /// امتداد مناسب لنوع MIME (للملفات المنزَّلة كي تتعرّف عليها المشغّلات)، أو '' إن لم يُعرف.
  static String extensionFromMime(String mime) {
    for (final e in _mimeByExt.entries) {
      if (e.value == mime) return e.key;
    }
    return '';
  }

  static String extensionOf(String path) {
    final name = path.split('/').last.split('\\').last;
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  /// نوع MIME من الامتداد، أو application/octet-stream إن لم يُعرف.
  static String mimeFromPath(String path) => _mimeByExt[extensionOf(path)] ?? 'application/octet-stream';

  /// نوع الرسالة المناسب لملف بحسب MIME (الصور والفيديو والصوت، وغيرها ملف).
  static MessageType typeFromMime(String mime) {
    if (mime.startsWith('image/')) return MessageType.image;
    if (mime.startsWith('video/')) return MessageType.video;
    if (mime.startsWith('audio/')) return MessageType.audio;
    return MessageType.file;
  }

  static bool isMedia(MessageType t) => t != MessageType.text && t != MessageType.location && t != MessageType.call;

  static bool isValidLocation(double lat, double lng) =>
      lat.isFinite && lng.isFinite && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;

  /// اسم ملف آمن للحفظ محليًا (بدون مسارات ولا محارف خطرة).
  static String safeFileName(String name) {
    final base = name.split('/').last.split('\\').last.trim();
    final cleaned = base.replaceAll(RegExp(r'[^\w.\- \u0600-\u06FF]'), '_');
    return cleaned.isEmpty ? 'file' : cleaned;
  }

  /// حجم مقروء: 1.5 MB.
  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// مدة مقروءة: 1:05.
  static String formatDuration(int ms) {
    final s = (ms / 1000).round();
    final m = s ~/ 60;
    final r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }
}

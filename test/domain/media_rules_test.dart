import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/domain/media_rules.dart';

void main() {
  test('نوع MIME من الامتداد (بحروف كبيرة ومسارات)', () {
    expect(MediaRules.mimeFromPath('/a/b/photo.JPG'), 'image/jpeg');
    expect(MediaRules.mimeFromPath('voice.m4a'), 'audio/mp4');
    expect(MediaRules.mimeFromPath('x.unknown'), 'application/octet-stream');
    expect(MediaRules.mimeFromPath('noext'), 'application/octet-stream');
    expect(MediaRules.mimeFromPath('.hidden'), 'application/octet-stream');
  });

  test('نوع الرسالة من MIME', () {
    expect(MediaRules.typeFromMime('image/png'), MessageType.image);
    expect(MediaRules.typeFromMime('video/mp4'), MessageType.video);
    expect(MediaRules.typeFromMime('audio/ogg'), MessageType.audio);
    expect(MediaRules.typeFromMime('application/pdf'), MessageType.file);
  });

  test('الامتداد من MIME', () {
    expect(MediaRules.extensionFromMime('image/png'), 'png');
    expect(MediaRules.extensionFromMime('application/octet-stream'), '');
  });

  test('isMedia: النص والموقع ليسا ملفات', () {
    expect(MediaRules.isMedia(MessageType.text), isFalse);
    expect(MediaRules.isMedia(MessageType.location), isFalse);
    expect(MediaRules.isMedia(MessageType.call), isFalse);
    expect(MediaRules.isMedia(MessageType.image), isTrue);
    expect(MediaRules.isMedia(MessageType.file), isTrue);
  });

  test('صحة الإحداثيات', () {
    expect(MediaRules.isValidLocation(24.7, 46.7), isTrue);
    expect(MediaRules.isValidLocation(91, 0), isFalse);
    expect(MediaRules.isValidLocation(0, -181), isFalse);
    expect(MediaRules.isValidLocation(double.nan, 0), isFalse);
    expect(MediaRules.isValidLocation(double.infinity, 0), isFalse);
  });

  test('اسم ملف آمن: يمنع المسارات ويحافظ على العربية', () {
    expect(MediaRules.safeFileName('../../etc/passwd'), 'passwd');
    expect(MediaRules.safeFileName('تقرير 1.pdf'), 'تقرير 1.pdf');
    expect(MediaRules.safeFileName('a<b>:c?.txt'), 'a_b__c_.txt');
    expect(MediaRules.safeFileName('   '), 'file');
  });

  test('تنسيق الحجم والمدة', () {
    expect(MediaRules.formatSize(500), '500 B');
    expect(MediaRules.formatSize(1536), '1.5 KB');
    expect(MediaRules.formatSize(3 * 1024 * 1024), '3.0 MB');
    expect(MediaRules.formatDuration(65000), '1:05');
    expect(MediaRules.formatDuration(4000), '0:04');
  });
}

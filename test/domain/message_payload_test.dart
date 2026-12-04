import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/attachment.dart';
import 'package:mychat/domain/entities/message_payload.dart';
import 'package:mychat/domain/entities/message_status.dart';

void main() {
  const image = Attachment(
    id: 'a1',
    messageId: 'm1',
    type: MessageType.image,
    localPath: '/private/local/path.jpg',
    remoteUrl: 'attachments/c/m1/a1',
    fileKey: 'S0VZ',
    mimeType: 'image/jpeg',
    sizeBytes: 1234,
    width: 800,
    height: 600,
  );

  test('ذهاب وإياب: كل الحقول ما عدا المسار المحلي', () {
    final json = const MessagePayload(caption: 'تعليق', attachments: [image]).encode();
    expect(json.contains('/private/local/path.jpg'), isFalse, reason: 'المسار المحلي لا يغادر الجهاز');

    final back = MessagePayload.decode(json, messageId: 'm1')!;
    expect(back.caption, 'تعليق');
    final a = back.attachments.single;
    expect(a.id, 'a1');
    expect(a.type, MessageType.image);
    expect(a.remoteUrl, 'attachments/c/m1/a1');
    expect(a.fileKey, 'S0VZ');
    expect(a.mimeType, 'image/jpeg');
    expect(a.sizeBytes, 1234);
    expect(a.width, 800);
    expect(a.height, 600);
    expect(a.localPath, isNull);
    expect(a.messageId, 'm1');
  });

  test('الموقع والملف: الإحداثيات والاسم', () {
    const loc = Attachment(id: 'l', messageId: 'm', type: MessageType.location, latitude: 24.7136, longitude: 46.6753);
    const file = Attachment(id: 'f', messageId: 'm', type: MessageType.file, fileName: 'تقرير.pdf', durationMs: 5);
    final back = MessagePayload.decode(const MessagePayload(attachments: [loc, file]).encode(), messageId: 'm')!;
    expect(back.attachments[0].latitude, 24.7136);
    expect(back.attachments[0].longitude, 46.6753);
    expect(back.attachments[1].fileName, 'تقرير.pdf');
    expect(back.attachments[1].durationMs, 5);
  });

  test('حمولة غير صالحة تعيد null', () {
    expect(MessagePayload.decode('نص عادي', messageId: 'm'), isNull);
    expect(MessagePayload.decode('[]', messageId: 'm'), isNull);
    expect(MessagePayload.decode('{"v":2,"attachments":[]}', messageId: 'm'), isNull);
    expect(MessagePayload.decode('{"v":1,"attachments":[{"type":"image"}]}', messageId: 'm'), isNull);
    expect(MessagePayload.decode('{"v":1,"attachments":["x"]}', messageId: 'm'), isNull);
  });

  test('تعليق مفقود = نص فارغ', () {
    final p = MessagePayload.decode('{"v":1,"attachments":[{"id":"x","type":"audio"}]}', messageId: 'm')!;
    expect(p.caption, '');
    expect(p.attachments.single.type, MessageType.audio);
  });
}

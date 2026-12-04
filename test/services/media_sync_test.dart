import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/conversation_ids.dart';
import 'package:mychat/domain/entities/attachment.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_payload.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/media_rules.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/services/media/attachment_uploader.dart';
import 'package:mychat/services/media/media_downloader.dart';
import 'package:mychat/services/sync/chat_service.dart';
import 'package:mychat/services/sync/peer_resolver.dart';
import 'package:mychat/services/sync/sync_engine.dart';

import '../helpers/fakes.dart';

const me = 'me';
const bob = 'bob';
final convBob = ConversationIds.direct(me, bob);

AppUser user(String uid, String key) => AppUser(uid: uid, displayName: uid, phone: '+1$uid', publicKey: key);

void main() {
  late FakeChatLocalStore store;
  late FakeRemote remote;
  late FakeUserDirectory dir;
  late FakeLocalFiles files;
  late FakeBlobStorage blobs;
  late FakeFileCipher fileCipher;
  late SyncEngine engine;
  late ChatService chats;
  late DateTime clock;
  var idCounter = 0;

  setUp(() async {
    store = FakeChatLocalStore();
    remote = FakeRemote();
    dir = FakeUserDirectory()..byUid[bob] = user(bob, 'pkBob');
    files = FakeLocalFiles();
    blobs = FakeBlobStorage();
    fileCipher = FakeFileCipher();
    clock = DateTime(2026, 1, 1, 12);
    idCounter = 0;
    engine = SyncEngine(
      myUid: me,
      store: store,
      remote: remote,
      peers: PeerResolver(store, dir),
      cipher: FakeCipher('pkMe'),
      uploader: AttachmentUploader(
        cipher: fileCipher,
        blobs: blobs,
        files: files,
        pathFor: (c, m, a) => 'attachments/$c/$m/$a',
      ),
      now: () => clock,
    );
    chats = ChatService(
      myUid: me,
      store: store,
      engine: engine,
      files: files,
      newId: () => 'id${++idCounter}',
      now: () => clock,
    );
    await store.upsertConversation(id: convBob, kind: ConversationKind.direct, memberIds: [me, bob]);
  });

  tearDown(() => engine.dispose());

  Uint8List bytes(List<int> b) => Uint8List.fromList(b);

  group('إرسال الملفات', () {
    test('صورة: تُنسخ لمجلد دائم، تُرفع مشفّرة، والحمولة المشفّرة تحمل المفتاح والمسار', () async {
      files.files['/tmp/p.jpg'] = bytes([1, 2, 3, 4]);
      final m = await chats.sendFile(convBob, sourcePath: '/tmp/p.jpg', type: MessageType.image, fileName: 'p.jpg', width: 40, height: 30, caption: ' جميلة ');
      expect(m, isNotNull);
      expect(m!.body, 'جميلة');
      expect(m.attachments.single.localPath, startsWith('/media/'));
      expect(m.attachments.single.mimeType, 'image/jpeg');
      expect(m.attachments.single.sizeBytes, 4);

      await pumpEventQueue();

      // رُفع الملف مشفّرًا (ليس البايتات الأصلية).
      final path = 'attachments/$convBob/${m.id}/${m.attachments.single.id}';
      expect(blobs.blobs.keys, [path]);
      expect(blobs.blobs[path], isNot(equals(bytes([1, 2, 3, 4]))));

      // الرسالة أُرسلت بنوع image، والحمولة المشفّرة تحوي المفتاح والمسار ولا تحوي المسار المحلي.
      final sent = remote.sent.single;
      expect(sent.type, 'image');
      final plain = sent.ciphertext.substring('pkMe->pkBob|'.length);
      expect(plain.contains('/media/'), isFalse);
      final payload = MessagePayload.decode(plain, messageId: m.id)!;
      expect(payload.caption, 'جميلة');
      expect(payload.attachments.single.remoteUrl, path);
      expect(payload.attachments.single.fileKey, 'k0');
      expect(payload.attachments.single.width, 40);
      expect(store.messages[m.id]!.status, MessageStatus.sent);
      // المسار والمفتاح حُفظا محليًا بعد الرفع.
      expect(store.messages[m.id]!.attachments.single.remoteUrl, path);
      expect(store.messages[m.id]!.attachments.single.fileKey, 'k0');
    });

    test('فشل الرفع مؤقتًا: تبقى pending ثم تنجح دون رفع مكرر بعد نجاح الرفع', () async {
      files.files['/tmp/v.mp4'] = bytes([9, 9]);
      blobs.uploadError = Exception('offline');
      final m = await chats.sendFile(convBob, sourcePath: '/tmp/v.mp4', type: MessageType.video, fileName: 'v.mp4');
      await pumpEventQueue();
      expect(store.messages[m!.id]!.status, MessageStatus.pending);
      expect(store.messages[m.id]!.retryCount, 1);
      expect(remote.sent, isEmpty);

      blobs.uploadError = null;
      await engine.flushOutbox();
      expect(store.messages[m.id]!.status, MessageStatus.sent);
      expect(blobs.uploads, 1);
    });

    test('فشل إرسال الرسالة بعد الرفع: إعادة المحاولة لا ترفع الملف ثانية', () async {
      files.files['/tmp/a.m4a'] = bytes([5]);
      remote.sendError = Exception('timeout');
      final m = await chats.sendFile(convBob, sourcePath: '/tmp/a.m4a', type: MessageType.audio, durationMs: 3000);
      await pumpEventQueue();
      expect(blobs.uploads, 1);
      expect(store.messages[m!.id]!.status, MessageStatus.pending);

      remote.sendError = null;
      await engine.flushOutbox();
      expect(blobs.uploads, 1);
      expect(store.messages[m.id]!.status, MessageStatus.sent);
      final payload = MessagePayload.decode(remote.sent.single.ciphertext.substring('pkMe->pkBob|'.length), messageId: m.id)!;
      expect(payload.attachments.single.durationMs, 3000);
    });

    test('الملف المحلي اختفى: failed دون محاولات', () async {
      await store.insertMessageIfAbsent(
        Message(
          id: 'm1',
          conversationId: convBob,
          senderId: me,
          type: MessageType.file,
          createdAt: DateTime(2026, 1, 1, 11),
          body: '',
          attachments: const [Attachment(id: 'a1', messageId: 'm1', type: MessageType.file, localPath: '/gone.pdf')],
        ),
        incoming: false,
      );
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.failed);
      expect(remote.sent, isEmpty);
      expect(blobs.uploads, 0);
    });

    test('ملف غير صالح لا يُحفظ: فارغ أو غير موجود أو تعليق طويل', () async {
      files.files['/tmp/empty'] = bytes([]);
      files.files['/tmp/ok.png'] = bytes([1]);
      expect(await chats.sendFile(convBob, sourcePath: '/tmp/empty', type: MessageType.file), isNull);
      expect(await chats.sendFile(convBob, sourcePath: '/tmp/missing', type: MessageType.file), isNull);
      expect(
        await chats.sendFile(convBob, sourcePath: '/tmp/ok.png', type: MessageType.image, caption: 'x' * (MediaRules.maxCaptionLength + 1)),
        isNull,
      );
      expect(await chats.sendFile(convBob, sourcePath: '/tmp/ok.png', type: MessageType.text), isNull);
      expect(store.messages, isEmpty);
    });

    test('موقع: بلا رفع، والإحداثيات داخل الحمولة المشفّرة', () async {
      final m = await chats.sendLocation(convBob, 24.7136, 46.6753);
      await pumpEventQueue();
      expect(blobs.uploads, 0);
      expect(remote.sent.single.type, 'location');
      final payload = MessagePayload.decode(remote.sent.single.ciphertext.substring('pkMe->pkBob|'.length), messageId: m!.id)!;
      expect(payload.attachments.single.latitude, 24.7136);
      expect(payload.attachments.single.longitude, 46.6753);
      expect(store.messages[m.id]!.status, MessageStatus.sent);
    });

    test('موقع بإحداثيات غير صالحة لا يُحفظ', () async {
      expect(await chats.sendLocation(convBob, 100, 0), isNull);
      expect(store.messages, isEmpty);
    });

    test('بلا uploader: رسالة وسائط تصبح failed', () async {
      final bare = SyncEngine(
        myUid: me,
        store: store,
        remote: remote,
        peers: PeerResolver(store, dir),
        cipher: FakeCipher('pkMe'),
        now: () => clock,
      );
      addTearDown(bare.dispose);
      files.files['/tmp/p.png'] = bytes([1]);
      final m = await ChatService(myUid: me, store: store, engine: bare, files: files, newId: () => 'x${++idCounter}', now: () => clock)
          .sendFile(convBob, sourcePath: '/tmp/p.png', type: MessageType.image);
      await pumpEventQueue();
      expect(store.messages[m!.id]!.status, MessageStatus.failed);
    });
  });

  group('الرد', () {
    test('sendText يحفظ replyToId ويرسله', () async {
      await chats.sendText(convBob, 'رد', replyToId: 'orig');
      await pumpEventQueue();
      expect(store.messages['id1']!.replyToId, 'orig');
      expect(remote.sent.single.replyToId, 'orig');
    });
  });

  group('الوارد', () {
    RemoteMessage incomingMedia(String id, String type, String plain, {String from = bob}) => RemoteMessage(
          id: id,
          conversationId: convBob,
          senderId: from,
          type: type,
          ciphertext: 'pkBob->pkMe|$plain',
          nonce: 'n',
          createdAt: DateTime(2026, 1, 1, 11),
        );

    test('صورة واردة: تُحفظ بمرفقها بلا مسار محلي وتُرسل إشعار استلام', () async {
      final plain = const MessagePayload(caption: 'انظر', attachments: [
        Attachment(id: 'a1', messageId: 'ignored', type: MessageType.image, remoteUrl: 'attachments/c/r1/a1', fileKey: 'k0', width: 10, height: 20),
      ]).encode();
      await engine.handleRemoteMessage(incomingMedia('r1', 'image', plain));

      final m = store.messages['r1']!;
      expect(m.type, MessageType.image);
      expect(m.body, 'انظر');
      expect(m.status, MessageStatus.delivered);
      final a = m.attachments.single;
      expect(a.messageId, 'r1');
      expect(a.remoteUrl, 'attachments/c/r1/a1');
      expect(a.fileKey, 'k0');
      expect(a.localPath, isNull);
      expect(remote.acks.single.ids, ['r1']);
    });

    test('موقع وارد', () async {
      final plain = const MessagePayload(attachments: [
        Attachment(id: 'l', messageId: 'x', type: MessageType.location, latitude: 1.5, longitude: 2.5),
      ]).encode();
      await engine.handleRemoteMessage(incomingMedia('r2', 'location', plain));
      expect(store.messages['r2']!.attachments.single.latitude, 1.5);
      expect(store.messages['r2']!.body, '');
    });

    test('حمولة تالفة: تُحفظ بنص null (تعذّر فك التشفير) دون مرفقات', () async {
      await engine.handleRemoteMessage(incomingMedia('r3', 'image', 'ليست JSON'));
      expect(store.messages['r3']!.body, isNull);
      expect(store.messages['r3']!.attachments, isEmpty);
    });

    test('نوع وسائط بلا مرفقات: يُعامل كتالف', () async {
      await engine.handleRemoteMessage(incomingMedia('r4', 'video', const MessagePayload().encode()));
      expect(store.messages['r4']!.body, isNull);
    });
  });

  group('MediaDownloader', () {
    late MediaDownloader downloader;

    setUp(() {
      downloader = MediaDownloader(store: store, blobs: blobs, cipher: fileCipher, files: files);
    });

    Future<Attachment> receivedImage(List<int> plain) async {
      final enc = await fileCipher.encrypt(bytes(plain));
      blobs.blobs['attachments/c/r1/a1'] = enc.bytes;
      final payload = MessagePayload(attachments: [
        Attachment(id: 'a1', messageId: 'r1', type: MessageType.image, remoteUrl: 'attachments/c/r1/a1', fileKey: enc.key, mimeType: 'image/png'),
      ]).encode();
      await engine.handleRemoteMessage(RemoteMessage(
        id: 'r1',
        conversationId: convBob,
        senderId: bob,
        type: 'image',
        ciphertext: 'pkBob->pkMe|$payload',
        nonce: 'n',
        createdAt: DateTime(2026, 1, 1, 11),
      ));
      return store.messages['r1']!.attachments.single;
    }

    test('ينزّل ويفك التشفير ويحفظ المسار المحلي', () async {
      final a = await receivedImage([7, 8, 9]);
      final path = await downloader.ensureLocal(a);
      expect(files.files[path], bytes([7, 8, 9]));
      expect(path, endsWith('.png'));
      expect(store.messages['r1']!.attachments.single.localPath, path);
    });

    test('طلبان متزامنان ينزّلان مرة واحدة', () async {
      final a = await receivedImage([1]);
      final results = await Future.wait([downloader.ensureLocal(a), downloader.ensureLocal(a)]);
      expect(results[0], results[1]);
      expect(files.files.length, 1);
    });

    test('الملف المحلي موجود: لا تنزيل', () async {
      final a = await receivedImage([1]);
      final first = await downloader.ensureLocal(a);
      blobs.blobs.clear();
      final again = await downloader.ensureLocal(store.messages['r1']!.attachments.single);
      expect(again, first);
    });

    test('محذوف من السحابة أو مفتاح خاطئ: MediaUnavailable', () async {
      final a = await receivedImage([1]);
      blobs.blobs.clear();
      await expectLater(downloader.ensureLocal(a), throwsA(isA<MediaUnavailable>()));

      final enc = await fileCipher.encrypt(bytes([2]));
      blobs.blobs['attachments/c/r1/a1'] = enc.bytes;
      await expectLater(downloader.ensureLocal(a.copyWith(fileKey: 'wrong')), throwsA(isA<MediaUnavailable>()));
    });

    test('فشل شبكة مؤقت لا يُحوَّل إلى MediaUnavailable', () async {
      final a = await receivedImage([1]);
      final broken = MediaDownloader(store: store, blobs: _FailingBlobs(), cipher: fileCipher, files: files);
      await expectLater(broken.ensureLocal(a), throwsA(isA<Exception>().having((e) => e is MediaUnavailable, 'permanent', isFalse)));
    });

    test('مرفق بلا مسار بعيد: MediaUnavailable', () async {
      const a = Attachment(id: 'z', messageId: 'm', type: MessageType.file);
      await expectLater(downloader.ensureLocal(a), throwsA(isA<MediaUnavailable>()));
    });
  });
}

class _FailingBlobs extends FakeBlobStorage {
  @override
  Future<Uint8List> download(String path) async => throw Exception('offline');
}

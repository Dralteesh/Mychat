import 'dart:async';

import '../../core/constants/mesh_constants.dart';
import '../../domain/conversation_ids.dart';
import '../../domain/entities/attachment.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_payload.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/chat_local_store.dart';
import '../../domain/repositories/remote_chat_gateway.dart';
import '../../domain/media_rules.dart';
import '../crypto/group_message_cipher.dart';
import '../crypto/message_cipher.dart';
import '../media/attachment_uploader.dart';
import '../mesh/mesh_envelope.dart';
import 'peer_resolver.dart';

/// meshed: خرجت عبر الـMesh وبقيت pending (تصل السحابة لاحقًا إن عاد الإنترنت)؛ لا توقف المحادثة.
enum _Outcome { sent, meshed, transient, permanent }

/// يزامن الصندوق المحلي مع السحابة:
///  - الصادر: pending ← (تشفير + إرسال) ← sent، ثم delivered/read من إشعارات الطرف الآخر.
///  - الوسائط: ترفع المرفقات مشفّرة أولًا ثم ترسل الرسالة (المفاتيح داخل الحمولة المشفّرة).
///  - الوارد: فك تشفير وحفظ محلي (delivered) ثم إشعار استلام؛ read عند فتح المحادثة.
///  - الـMesh (اختياري، نص فردي فقط): عند غياب الإنترنت أو فشل الإرسال المؤقت تُرسل الرسالة
///    المشفّرة نفسها عبر [meshSend] وتبقى pending؛ يصلها delivered بـACK الـMesh، أو sent عند عودة الإنترنت.
/// الأخطاء المؤقتة (شبكة) تُبقي الرسالة pending؛ الدائمة فقط تجعلها failed.
class SyncEngine {
  SyncEngine({
    required this.myUid,
    required ChatLocalStore store,
    required RemoteChatGateway remote,
    required PeerResolver peers,
    required MessageCipher cipher,
    AttachmentUploader? uploader,
    GroupMessageCipher? groupCipher,
    Future<bool> Function(MeshEnvelope envelope)? meshSend,
    bool Function()? isOnline,
    DateTime Function()? now,
  })  : _store = store,
        _meshSend = meshSend,
        _isOnline = isOnline,
        _groupCipher = groupCipher,
        _uploader = uploader,
        _remote = remote,
        _peers = peers,
        _cipher = cipher,
        _now = now ?? DateTime.now;

  final String myUid;
  final ChatLocalStore _store;
  final RemoteChatGateway _remote;
  final PeerResolver _peers;
  final MessageCipher _cipher;
  final AttachmentUploader? _uploader;
  final GroupMessageCipher? _groupCipher;
  final Future<bool> Function(MeshEnvelope envelope)? _meshSend;

  /// null = نفترض أن الإنترنت متاح ونجرّب السحابة دائمًا.
  final bool Function()? _isOnline;
  final DateTime Function() _now;

  /// رسائل سُلّمت للـMesh في هذه الجلسة (لا نعيد إدخالها في كل جولة تفريغ).
  final _meshQueued = <String>{};

  StreamSubscription<List<RemoteConversation>>? _convSub;
  final _msgSubs = <String, StreamSubscription<List<RemoteMessage>>>{};
  String? _activeConversationId;
  bool _flushing = false;
  bool _flushAgain = false;
  bool _disposed = false;

  /// سلسلة تسلسلية لأحداث السحابة كي لا يتزامن إدراج نفس الرسالة مرتين.
  Future<void> _chain = Future<void>.value();

  /// يكتمل عند انتهاء كل ما في السلسلة حاليًا (للاختبارات).
  Future<void> get idle => _chain;

  void start() {
    _convSub = _remote.watchConversations(myUid).listen(
          (list) => _enqueue(() => syncConversations(list)),
          onError: (_) {},
        );
    unawaited(flushOutbox());
  }

  void dispose() {
    _disposed = true;
    _convSub?.cancel();
    for (final s in _msgSubs.values) {
      s.cancel();
    }
    _msgSubs.clear();
  }

  /// المحادثة المفتوحة حاليًا: الواردة فيها تُعلَّم مقروءة فورًا.
  void setActiveConversation(String? id) => _activeConversationId = id;

  /// المحادثة المفتوحة الآن (لا إشعار داخلي لها).
  String? get activeConversationId => _activeConversationId;

  void _enqueue(Future<void> Function() job) {
    _chain = _chain.then((_) => job()).catchError((_) {});
  }

  // ── المحادثات ──

  Future<void> syncConversations(List<RemoteConversation> list) async {
    final active = <String>{};
    for (final c in list) {
      if (!c.memberIds.contains(myUid)) continue;
      active.add(c.id);
      final isGroup = c.kind == ConversationKind.group.name;
      await _store.upsertConversation(
        id: c.id,
        kind: isGroup ? ConversationKind.group : ConversationKind.direct,
        memberIds: c.memberIds,
        adminIds: c.adminIds,
        title: c.title,
      );
      // تغييرات المجموعة (عنوان/أعضاء/مشرفون) من الآخرين.
      if (isGroup) {
        await _store.updateGroupInfo(c.id, title: c.title ?? '', memberIds: c.memberIds, adminIds: c.adminIds);
      }
      for (final uid in c.memberIds.where((u) => u != myUid)) {
        try {
          await _peers.resolve(uid);
        } catch (_) {/* يُجلب لاحقًا عند الحاجة */}
      }
      if (_disposed || _msgSubs.containsKey(c.id)) continue;
      _msgSubs[c.id] = _remote.watchMessages(c.id).listen(
            (batch) => _enqueue(() async {
              final sorted = [...batch]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
              for (final m in sorted) {
                await handleRemoteMessage(m);
              }
            }),
            onError: (_) {},
          );
    }
    // محادثات اختفت من الاستعلام (مثل الإزالة من مجموعة): نوقف الاستماع ونُبقي السجل المحلي.
    for (final id in _msgSubs.keys.where((id) => !active.contains(id)).toList()) {
      await _msgSubs.remove(id)?.cancel();
    }
  }

  // ── الصادر ──

  Future<void> flushOutbox() async {
    if (_disposed) return;
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    _flushing = true;
    try {
      do {
        _flushAgain = false;
        await _flushOnce();
      } while (_flushAgain && !_disposed);
    } finally {
      _flushing = false;
    }
  }

  Future<void> _flushOnce() async {
    final pending = await _store.pendingOutbox();
    final blocked = <String>{};
    for (final m in pending) {
      if (_disposed) return;
      // الحفاظ على الترتيب داخل المحادثة: فشل مؤقت يوقفها في هذه الجولة.
      if (blocked.contains(m.conversationId)) continue;
      final outcome = await _sendOne(m);
      if (outcome == _Outcome.transient) blocked.add(m.conversationId);
    }
  }

  Future<_Outcome> _sendOne(Message m) async {
    final conv = await _store.getConversation(m.conversationId);
    if (conv == null) return _fail(m);
    if (conv.kind == ConversationKind.group) return _sendGroup(m, conv);
    final peerId = ConversationIds.otherMember(conv.memberIds, myUid);
    if (peerId == null) return _fail(m);

    AppUser? peer;
    try {
      peer = await _peers.resolve(peerId);
    } catch (_) {
      return _retryLater(m);
    }
    if (peer == null || peer.publicKey.isEmpty) return _fail(m);

    // النص الصريح: النص نفسه للرسائل النصية، وحمولة JSON (تعليق + مرفقات) لغيرها.
    final String plaintext;
    if (m.type == MessageType.text) {
      plaintext = m.body ?? '';
    } else {
      final prepared = await _prepareAttachments(m);
      if (prepared.outcome != null) return prepared.outcome!;
      plaintext = MessagePayload(caption: m.body ?? '', attachments: prepared.attachments).encode();
    }

    final EncryptedPayload payload;
    try {
      payload = await _cipher.encrypt(plaintext: plaintext, recipientPublicKey: peer.publicKey);
    } catch (_) {
      return _fail(m);
    }

    // دون إنترنت: لا ننتظر مهلة السحابة، نمرّ للـMesh مباشرة (تبقى pending).
    final offline = _isOnline != null && !_isOnline!();
    if (offline && m.type == MessageType.text && _meshSend != null) {
      return await _viaMesh(m, peerId, payload) ? _Outcome.meshed : _Outcome.transient;
    }

    try {
      await _remote.sendMessage(
        RemoteMessage(
          id: m.id,
          conversationId: m.conversationId,
          senderId: myUid,
          type: m.type.name,
          ciphertext: payload.ciphertext,
          nonce: payload.nonce,
          createdAt: m.createdAt,
          replyToId: m.replyToId,
        ),
        memberIds: conv.memberIds,
      );
    } on PermanentSendFailure {
      return _fail(m);
    } catch (_) {
      if (m.type == MessageType.text && await _viaMesh(m, peerId, payload)) {
        await _store.bumpRetry(m.id);
        return _Outcome.meshed;
      }
      return _retryLater(m);
    }

    await _store.transition(m.id, MessageStatus.sent, at: _now());
    return _Outcome.sent;
  }

  /// يسلّم الرسالة المشفّرة نفسها للـMesh (نص فردي فقط). true إن سُلّمت الآن أو سابقًا في هذه الجلسة.
  /// الموجّه يوقّعها ويحفظها في طابوره ويرسلها فورًا للأقران أو عند اتصال أحدهم لاحقًا.
  Future<bool> _viaMesh(Message m, String peerId, EncryptedPayload payload) async {
    final send = _meshSend;
    if (send == null) return false;
    if (_meshQueued.contains(m.id)) return true;
    if (payload.ciphertext.length > MeshConstants.maxCiphertextChars) return false;
    try {
      await send(MeshEnvelope.message(
        id: m.id,
        from: myUid,
        to: peerId,
        at: m.createdAt,
        nonce: payload.nonce,
        ciphertext: payload.ciphertext,
      ));
      _meshQueued.add(m.id);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// إرسال جماعي: مفتاح عام لكل عضو (غيري)، ثم غلاف لكل واحد. فشل شبكة في جلب المفاتيح مؤقت.
  Future<_Outcome> _sendGroup(Message m, Conversation conv) async {
    final cipher = _groupCipher;
    if (cipher == null) return _fail(m);

    final keys = <String, String>{};
    for (final uid in conv.memberIds) {
      if (uid == myUid) continue;
      try {
        keys[uid] = (await _peers.resolve(uid))?.publicKey ?? '';
      } catch (_) {
        return _retryLater(m);
      }
    }

    final prepared = await _plaintextFor(m);
    if (prepared.outcome != null) return prepared.outcome!;

    final GroupEncrypted enc;
    try {
      enc = await cipher.encrypt(plaintext: prepared.plaintext!, memberPublicKeys: keys);
    } catch (_) {
      return _fail(m); // لا مستلم بمفتاح صالح
    }

    try {
      await _remote.sendMessage(
        RemoteMessage(
          id: m.id,
          conversationId: m.conversationId,
          senderId: myUid,
          type: m.type.name,
          ciphertext: enc.ciphertext,
          nonce: '',
          keyEnvelopes: enc.keyEnvelopes,
          createdAt: m.createdAt,
          replyToId: m.replyToId,
        ),
        memberIds: conv.memberIds,
        isGroup: true,
      );
    } on PermanentSendFailure {
      return _fail(m);
    } catch (_) {
      return _retryLater(m);
    }

    await _store.transition(m.id, MessageStatus.sent, at: _now());
    return _Outcome.sent;
  }

  Future<({String? plaintext, _Outcome? outcome})> _plaintextFor(Message m) async {
    if (m.type == MessageType.text) return (plaintext: m.body ?? '', outcome: null);
    final prepared = await _prepareAttachments(m);
    if (prepared.outcome != null) return (plaintext: null, outcome: prepared.outcome);
    return (plaintext: MessagePayload(caption: m.body ?? '', attachments: prepared.attachments).encode(), outcome: null);
  }

  /// يرفع المرفقات التي تحتاج رفعًا (الموقع لا ملف له). يعيد outcome غير null عند الفشل.
  Future<({List<Attachment> attachments, _Outcome? outcome})> _prepareAttachments(Message m) async {
    if (m.attachments.isEmpty) return (attachments: const <Attachment>[], outcome: await _fail(m));
    if (!MediaRules.isMedia(m.type)) return (attachments: m.attachments, outcome: null); // موقع
    final uploader = _uploader;
    if (uploader == null) return (attachments: m.attachments, outcome: await _fail(m));

    final out = <Attachment>[];
    for (final a in m.attachments) {
      try {
        final uploaded = await uploader.upload(a, conversationId: m.conversationId);
        if (uploaded.remoteUrl != a.remoteUrl || uploaded.fileKey != a.fileKey) {
          // نحفظ المسار والمفتاح فورًا: إعادة المحاولة لا ترفع الملف من جديد.
          await _store.updateAttachment(a.id, remoteUrl: uploaded.remoteUrl, fileKey: uploaded.fileKey);
        }
        out.add(uploaded);
      } on AttachmentUnavailable {
        return (attachments: const <Attachment>[], outcome: await _fail(m));
      } catch (_) {
        return (attachments: const <Attachment>[], outcome: await _retryLater(m));
      }
    }
    return (attachments: out, outcome: null);
  }

  Future<_Outcome> _fail(Message m) async {
    await _store.transition(m.id, MessageStatus.failed);
    return _Outcome.permanent;
  }

  Future<_Outcome> _retryLater(Message m) async {
    await _store.bumpRetry(m.id);
    return _Outcome.transient;
  }

  // ── الوارد ──

  Future<void> handleRemoteMessage(RemoteMessage r) async {
    if (r.senderId == myUid) {
      await _applyReceipts(r);
    } else {
      await _receive(r);
    }
  }

  /// رسالتي ظهرت في السحابة: sent، ثم delivered/read حسب إشعارات الآخرين.
  Future<void> _applyReceipts(RemoteMessage r) async {
    final local = await _store.getMessage(r.id);
    if (local == null) return;
    final conv = await _store.getConversation(local.conversationId);
    final MessageStatus target;
    if (conv?.kind == ConversationKind.group) {
      // مجموعة: delivered عند استلام كل الأعضاء الآخرين، وread عند قراءتهم جميعًا.
      final others = conv!.memberIds.where((u) => u != myUid).toSet();
      bool all(Set<String> s) => others.isNotEmpty && others.every(s.contains);
      target = all(r.readBy)
          ? MessageStatus.read
          : all({...r.deliveredTo, ...r.readBy})
              ? MessageStatus.delivered
              : MessageStatus.sent;
    } else if (r.readBy.any((u) => u != myUid)) {
      target = MessageStatus.read;
    } else if (r.deliveredTo.any((u) => u != myUid)) {
      target = MessageStatus.delivered;
    } else {
      target = MessageStatus.sent;
    }
    await _store.transition(local.id, target, at: _now());
  }

  Future<void> _receive(RemoteMessage r) async {
    if (await _store.getMessage(r.id) != null) return; // تكرار

    final conv = await _store.getConversation(r.conversationId);
    // رسالة جماعية لمحادثة لم تُزامَن بعد: تُعاد المعالجة بعد مزامنة المحادثة.
    if (conv == null && r.keyEnvelopes.isNotEmpty) return;
    final isGroup = conv?.kind == ConversationKind.group;

    final dec = isGroup ? await _decryptGroup(r) : await _decrypt(r);
    if (dec.defer) return; // فشل شبكة أثناء جلب المفتاح: تُعاد المعالجة عند الحدث التالي

    final type = MessageType.fromName(r.type);
    var body = dec.body;
    var attachments = const <Attachment>[];
    if (type != MessageType.text && body != null) {
      final payload = MessagePayload.decode(body, messageId: r.id);
      if (payload == null || payload.attachments.isEmpty) {
        body = null; // حمولة غير صالحة: تُعامل كرسالة تعذّر فكها
      } else {
        body = payload.caption;
        attachments = payload.attachments;
      }
    }

    if (conv == null) {
      await _store.upsertConversation(
        id: r.conversationId,
        kind: ConversationKind.direct,
        memberIds: [r.senderId, myUid],
      );
    }

    final now = _now();
    final inserted = await _store.insertMessageIfAbsent(
      Message(
        id: r.id,
        conversationId: r.conversationId,
        senderId: r.senderId,
        type: type,
        createdAt: r.createdAt,
        body: body, // null = تعذّر فك التشفير
        replyToId: r.replyToId,
        attachments: attachments,
        status: MessageStatus.delivered,
        sentAt: r.createdAt,
        deliveredAt: now,
      ),
      incoming: true,
    );
    if (!inserted) return;

    _fireAck(r.conversationId, [r.id], read: false);
    if (_activeConversationId == r.conversationId) await markRead(r.conversationId);
  }

  // ── الـMesh ──

  /// رسالة نصية فردية وصلتني عبر الـMesh (موجّهة لي والتوقيع صحيح). يعيد true لتُرسل ACK.
  /// false (بلا ACK) إن تعذّر فكها أو لم يُعرف مفتاح المرسل محليًا. الموجّه سجّل المعرّف مشاهَدًا،
  /// فلن تُعاد عبر الـMesh، لكن المرسل سيرسلها عبر السحابة عند عودة الإنترنت.
  Future<bool> handleMeshMessage(MeshEnvelope env) async {
    if (_disposed) return false;
    if (env.type != MeshEnvelopeType.msg || env.to != myUid || env.from == myUid) return false;
    if (await _store.getMessage(env.id) != null) return true; // وصلت قبلًا (ربما عبر السحابة): نؤكد فقط

    final AppUser? peer;
    try {
      peer = await _peers.resolve(env.from);
    } catch (_) {
      return false;
    }
    if (peer == null || peer.publicKey.isEmpty) return false;

    final String body;
    try {
      body = await _cipher.decrypt(
        payload: EncryptedPayload(ciphertext: env.ciphertext, nonce: env.nonce),
        senderPublicKey: peer.publicKey,
      );
    } catch (_) {
      return false;
    }

    final convId = ConversationIds.direct(env.from, myUid);
    if (await _store.getConversation(convId) == null) {
      await _store.upsertConversation(id: convId, kind: ConversationKind.direct, memberIds: [env.from, myUid]);
    }

    final createdAt = DateTime.fromMillisecondsSinceEpoch(env.ts);
    await _store.insertMessageIfAbsent(
      Message(
        id: env.id,
        conversationId: convId,
        senderId: env.from,
        type: MessageType.text,
        createdAt: createdAt,
        body: body,
        status: MessageStatus.delivered,
        transport: Transport.mesh,
        sentAt: createdAt,
        deliveredAt: _now(),
        hopCount: env.hop,
      ),
      incoming: true,
    );
    if (_activeConversationId == convId) await markRead(convId);
    return true;
  }

  /// وصل ACK الـMesh لرسالة أرسلتُها: تصبح delivered (إن لم تكن أعلى).
  void onMeshAck(String messageId) {
    _enqueue(() async {
      await _store.transition(messageId, MessageStatus.delivered, at: _now());
    });
  }

  Future<({bool defer, String? body})> _decryptGroup(RemoteMessage r) async {
    final cipher = _groupCipher;
    if (cipher == null) return (defer: false, body: null);
    for (final refresh in const [false, true]) {
      final AppUser? peer;
      try {
        peer = await _peers.resolve(r.senderId, refresh: refresh);
      } catch (_) {
        return (defer: true, body: null);
      }
      if (peer == null || peer.publicKey.isEmpty) continue;
      try {
        final text = await cipher.decrypt(
          ciphertext: r.ciphertext,
          keyEnvelopes: r.keyEnvelopes,
          myUid: myUid,
          senderPublicKey: peer.publicKey,
        );
        return (defer: false, body: text);
      } on GroupCipherException catch (e) {
        // لا غلاف لي (انضممت بعد الرسالة) أو غلاف فاسد: تحديث المفتاح لن يفيد.
        if (e.error == GroupCipherError.noEnvelope || e.error == GroupCipherError.badEnvelope) break;
      }
    }
    return (defer: false, body: null);
  }

  Future<({bool defer, String? body})> _decrypt(RemoteMessage r) async {
    final payload = EncryptedPayload(ciphertext: r.ciphertext, nonce: r.nonce);
    for (final refresh in const [false, true]) {
      final AppUser? peer;
      try {
        peer = await _peers.resolve(r.senderId, refresh: refresh);
      } catch (_) {
        return (defer: true, body: null);
      }
      if (peer == null || peer.publicKey.isEmpty) continue;
      try {
        return (defer: false, body: await _cipher.decrypt(payload: payload, senderPublicKey: peer.publicKey));
      } catch (_) {
        // ربما تغيّر مفتاح المرسل: نعيد المحاولة بعد تحديثه.
      }
    }
    return (defer: false, body: null);
  }

  /// يعلّم واردات المحادثة مقروءة ويرسل إشعار القراءة.
  Future<void> markRead(String conversationId) async {
    final ids = await _store.markIncomingRead(conversationId, myUid, _now());
    if (ids.isEmpty) return;
    _fireAck(conversationId, ids, read: true);
  }

  /// الإشعارات لا تُنتظر: دون اتصال قد لا تكتمل حتى عودة الشبكة (SDK يحتفظ بالكتابة).
  void _fireAck(String conversationId, List<String> ids, {required bool read}) {
    unawaited(() async {
      try {
        await _remote.ack(conversationId: conversationId, messageIds: ids, uid: myUid, read: read);
      } catch (_) {}
    }());
  }
}

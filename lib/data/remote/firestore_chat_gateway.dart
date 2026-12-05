import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/repositories/remote_chat_gateway.dart';
import 'firestore_paths.dart';

class FirestoreChatGateway implements RemoteChatGateway {
  FirestoreChatGateway([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// دون اتصال لا تكتمل كتابات Firestore أبدًا؛ المهلة تحوّلها إلى فشل مؤقت (تُعاد لاحقًا).
  static const _writeTimeout = Duration(seconds: 15);

  @override
  Stream<List<RemoteConversation>> watchConversations(String uid) {
    return _db
        .collection(FirestorePaths.conversations)
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => RemoteConversation(
                  id: d.id,
                  kind: (d.data()['kind'] as String?) ?? 'direct',
                  memberIds: ((d.data()['memberIds'] as List?) ?? const []).cast<String>(),
                  adminIds: ((d.data()['adminIds'] as List?) ?? const []).cast<String>(),
                  title: d.data()['title'] as String?,
                ))
            .toList());
  }

  @override
  Stream<List<RemoteMessage>> watchMessages(String conversationId) {
    return _db
        .collection(FirestorePaths.messages(conversationId))
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final out = <RemoteMessage>[];
      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.removed) continue;
        final doc = change.doc;
        // كتابة محلية لم يؤكدها الخادم بعد ليست "إرسالًا" فعليًا.
        if (doc.metadata.hasPendingWrites) continue;
        final d = doc.data();
        final createdAt = d?['createdAt'];
        if (d == null || createdAt is! Timestamp) continue;
        out.add(RemoteMessage(
          id: doc.id,
          conversationId: conversationId,
          senderId: (d['senderId'] as String?) ?? '',
          type: (d['type'] as String?) ?? 'text',
          ciphertext: (d['ciphertext'] as String?) ?? '',
          nonce: (d['nonce'] as String?) ?? '',
          createdAt: createdAt.toDate(),
          replyToId: d['replyToId'] as String?,
          keyEnvelopes: {
            for (final e in ((d['keyEnvelopes'] as Map?) ?? const {}).entries)
              if (e.value is String) e.key as String: e.value as String,
          },
          deliveredTo: ((d['deliveredTo'] as Map?) ?? const {}).keys.cast<String>().toSet(),
          readBy: ((d['readBy'] as Map?) ?? const {}).keys.cast<String>().toSet(),
        ));
      }
      return out;
    });
  }

  @override
  Future<void> sendMessage(RemoteMessage m, {required List<String> memberIds, bool isGroup = false}) async {
    try {
      final convRef = _db.doc(FirestorePaths.conversation(m.conversationId));
      final lastMessage = {
        'id': m.id,
        'senderId': m.senderId,
        'type': m.type,
        'createdAt': Timestamp.fromDate(m.createdAt),
      };
      if (isGroup) {
        // المجموعة موجودة مسبقًا؛ القواعد تسمح للعضو بهذين الحقلين فقط.
        await convRef.update({'lastMessage': lastMessage, 'updatedAt': FieldValue.serverTimestamp()}).timeout(_writeTimeout);
      } else {
        // القواعد تتطلب وجود المحادثة قبل أي رسالة فيها (get() يرى الحالة السابقة للدفعة).
        await convRef.set({
          'kind': 'direct',
          'memberIds': memberIds,
          'adminIds': <String>[],
          'lastMessage': lastMessage,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).timeout(_writeTimeout);
      }

      final ref = _db.doc(FirestorePaths.message(m.conversationId, m.id));
      // set ثانية على مستند موجود = update ترفضه القواعد (serverTime)، فنتحقق أولًا لنبقى idempotent.
      final existing = await ref.get().timeout(_writeTimeout);
      if (existing.exists) {
        if (existing.metadata.hasPendingWrites) {
          throw TimeoutException('كتابة سابقة ما زالت معلّقة');
        }
        return;
      }
      await ref.set({
        'senderId': m.senderId,
        'type': m.type,
        'ciphertext': m.ciphertext,
        'nonce': m.nonce,
        if (m.keyEnvelopes.isNotEmpty) 'keyEnvelopes': m.keyEnvelopes,
        if (m.replyToId != null) 'replyToId': m.replyToId,
        'createdAt': Timestamp.fromDate(m.createdAt),
        'serverTime': FieldValue.serverTimestamp(),
        'deliveredTo': <String, Object>{},
        'readBy': <String, Object>{},
        'transport': 'internet',
      }).timeout(_writeTimeout);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'invalid-argument') {
        throw PermanentSendFailure(e.code);
      }
      rethrow;
    }
  }

  @override
  Future<void> ack({
    required String conversationId,
    required List<String> messageIds,
    required String uid,
    required bool read,
  }) {
    final batch = _db.batch();
    for (final id in messageIds) {
      batch.update(_db.doc(FirestorePaths.message(conversationId, id)), {
        // WriteBatch.update يقبل مفاتيح نصية فقط: المسار المنقوط يحدّث الحقل المتداخل لهذا المستخدم وحده.
        'deliveredTo.$uid': FieldValue.serverTimestamp(),
        if (read) 'readBy.$uid': FieldValue.serverTimestamp(),
      });
    }
    return batch.commit();
  }
}

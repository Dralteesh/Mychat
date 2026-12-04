import 'package:equatable/equatable.dart';

import 'attachment.dart';
import 'message_status.dart';

class Message extends Equatable {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    required this.createdAt,
    this.body,
    this.replyToId,
    this.attachments = const [],
    this.status = MessageStatus.pending,
    this.transport = Transport.internet,
    this.sentAt,
    this.deliveredAt,
    this.readAt,
    this.hopCount = 0,
    this.retryCount = 0,
  });

  /// UUID v4 يولّده العميل. هو مفتاح منع التكرار عبر الإنترنت والاتصال القريب والـMesh.
  final String id;
  final String conversationId;
  final String senderId;
  final MessageType type;
  final DateTime createdAt;

  /// النص الصريح محليًا فقط. أثناء النقل والتخزين السحابي يكون مشفّرًا.
  final String? body;
  final String? replyToId;
  final List<Attachment> attachments;
  final MessageStatus status;
  final Transport transport;
  final DateTime? sentAt;
  final DateTime? deliveredAt;
  final DateTime? readAt;

  /// عدد القفزات التي مرّت بها الرسالة في الـMesh (للتشخيص).
  final int hopCount;

  /// محاولات الإرسال الفاشلة (للتشخيص فقط).
  final int retryCount;

  Message copyWith({
    MessageStatus? status,
    Transport? transport,
    DateTime? sentAt,
    DateTime? deliveredAt,
    DateTime? readAt,
    List<Attachment>? attachments,
    int? hopCount,
    int? retryCount,
  }) =>
      Message(
        id: id,
        conversationId: conversationId,
        senderId: senderId,
        type: type,
        createdAt: createdAt,
        body: body,
        replyToId: replyToId,
        attachments: attachments ?? this.attachments,
        status: status ?? this.status,
        transport: transport ?? this.transport,
        sentAt: sentAt ?? this.sentAt,
        deliveredAt: deliveredAt ?? this.deliveredAt,
        readAt: readAt ?? this.readAt,
        hopCount: hopCount ?? this.hopCount,
        retryCount: retryCount ?? this.retryCount,
      );

  @override
  List<Object?> get props => [id, conversationId, senderId, type, createdAt, body, replyToId, attachments, status, transport, sentAt, deliveredAt, readAt, hopCount, retryCount];
}

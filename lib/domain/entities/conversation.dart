import 'package:equatable/equatable.dart';

import 'message.dart';

enum ConversationKind { direct, group }

class Conversation extends Equatable {
  const Conversation({
    required this.id,
    required this.kind,
    required this.memberIds,
    this.adminIds = const [],
    this.title,
    this.photoUrl,
    this.lastMessage,
    this.unreadCount = 0,
    this.draft,
    this.isMuted = false,
    this.pinnedAt,
    this.isArchived = false,
    this.updatedAt,
  });

  final String id;
  final ConversationKind kind;
  final List<String> memberIds;

  /// للمجموعات فقط.
  final List<String> adminIds;

  /// للمجموعات فقط؛ في المحادثة الفردية يُشتق من المستخدم الآخر.
  final String? title;
  final String? photoUrl;
  final Message? lastMessage;
  final int unreadCount;

  /// مسودة محلية غير مُرسلة.
  final String? draft;
  final bool isMuted;

  /// وقت التثبيت (محلي لهذا الجهاز)، null = غير مثبّتة.
  final DateTime? pinnedAt;
  final bool isArchived;
  final DateTime? updatedAt;

  bool get isPinned => pinnedAt != null;

  @override
  List<Object?> get props => [id, kind, memberIds, adminIds, title, photoUrl, lastMessage, unreadCount, draft, isMuted, pinnedAt, isArchived, updatedAt];
}

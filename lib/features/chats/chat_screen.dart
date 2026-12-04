import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/conversation_ids.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/sync/chat_service.dart';
import '../../services/sync/sync_engine.dart';
import 'chat_format.dart';
import 'chat_providers.dart';
import 'chats_screen.dart' show peerLabel;

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  SyncEngine? _engine;

  @override
  void initState() {
    super.initState();
    // نحتفظ بالمرجع لاستخدامه في dispose دون ref.
    _engine = ref.read(syncEngineProvider);
    _engine?.setActiveConversation(widget.conversationId);
    _engine?.markRead(widget.conversationId);
  }

  @override
  void dispose() {
    _engine?.setActiveConversation(null);
    _input.dispose();
    super.dispose();
  }

  Future<void> _send(ChatService? chats) async {
    final text = _input.text;
    if (chats == null || text.trim().isEmpty) return;
    _input.clear();
    await chats.sendText(widget.conversationId, text);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final me = ref.watch(myUidProvider) ?? '';
    final chats = ref.watch(chatServiceProvider);
    final conv = ref.watch(conversationProvider(widget.conversationId)).valueOrNull;
    final peerId = conv == null ? null : ConversationIds.otherMember(conv.memberIds, me);
    final title = peerId == null ? '…' : peerLabel(ref.watch(userProvider(peerId)));
    final messages = ref.watch(messagesProvider(widget.conversationId)).valueOrNull ?? const <Message>[];

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? Center(child: Text(l.noMessages))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: messages.length,
                    itemBuilder: (_, i) {
                      final m = messages[messages.length - 1 - i];
                      return _Bubble(
                        message: m,
                        mine: m.senderId == me,
                        onRetry: m.status == MessageStatus.failed ? () => chats?.retry(m.id) : null,
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [LengthLimitingTextInputFormatter(ChatService.maxTextLength)],
                      decoration: InputDecoration(hintText: l.messageHint, isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: l.send,
                    icon: const Icon(Icons.send),
                    onPressed: chats == null ? null : () => _send(chats),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, this.onRetry});

  final Message message;
  final bool mine;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final undecryptable = message.body == null;
    final bg = mine ? scheme.primaryContainer : scheme.surfaceContainerHighest;

    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onTap: onRetry,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                undecryptable ? l.cannotDecrypt : message.body!,
                style: undecryptable ? const TextStyle(fontStyle: FontStyle.italic) : null,
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatChatTime(context, message.createdAt), style: Theme.of(context).textTheme.labelSmall),
                  if (mine) ...[const SizedBox(width: 4), StatusTicks(message.status, size: 14)],
                ],
              ),
              if (onRetry != null)
                Text(l.tapToRetry, style: TextStyle(color: scheme.error, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../domain/conversation_ids.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/entities/user.dart';
import '../../l10n/gen/app_localizations.dart';
import '../connectivity/connection_banner.dart';
import 'chat_format.dart';
import 'chat_providers.dart';
import 'message_preview.dart';

/// اسم الطرف الآخر في محادثة فردية (الاسم ثم الهاتف ثم نقاط أثناء التحميل).
String peerLabel(AsyncValue<AppUser?> user) {
  final u = user.valueOrNull;
  if (u == null) return '…';
  final name = u.displayName.trim();
  return name.isNotEmpty ? name : u.phone;
}

class ChatsScreen extends ConsumerWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final convs = ref.watch(conversationsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.chats),
        actions: [
          IconButton(
            tooltip: l.newGroup,
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () => context.push(Routes.newGroup),
          ),
          IconButton(
            tooltip: l.callHistory,
            icon: const Icon(Icons.call_outlined),
            onPressed: () => context.push(Routes.callHistory),
          ),
          IconButton(
            tooltip: l.connection,
            icon: const Icon(Icons.wifi_tethering),
            onPressed: () => context.push(Routes.connection),
          ),
          IconButton(
            tooltip: l.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: l.newChat,
        onPressed: () => context.push(Routes.newChat),
        child: const Icon(Icons.chat_outlined),
      ),
      body: Column(
        children: [
          const ConnectionBanner(),
          Expanded(
            child: convs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(child: Text(l.errUnknown)),
        data: (list) => list.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(l.noChats, textAlign: TextAlign.center)))
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                itemBuilder: (_, i) => _ConversationTile(list[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationTile extends ConsumerWidget {
  const _ConversationTile(this.conv);

  final Conversation conv;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final me = ref.watch(myUidProvider) ?? '';
    final isGroup = conv.kind == ConversationKind.group;
    final peerId = isGroup ? null : ConversationIds.otherMember(conv.memberIds, me);
    final name = isGroup
        ? ((conv.title ?? '').isEmpty ? '…' : conv.title!)
        : (peerId == null ? '…' : peerLabel(ref.watch(userProvider(peerId))));
    final last = conv.lastMessage;
    // سجل المكالمة رسالة نظام: بلا علامات حالة.
    final mine = last != null && last.senderId == me && last.type != MessageType.call;
    final preview = last == null ? '' : messagePreview(l, last);

    return ListTile(
      leading: CircleAvatar(child: isGroup ? const Icon(Icons.group) : Text(name.characters.first)),
      title: Row(
        children: [
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (conv.isMuted) const Padding(padding: EdgeInsetsDirectional.only(start: 4), child: Icon(Icons.notifications_off_outlined, size: 16)),
        ],
      ),
      subtitle: Row(
        children: [
          if (mine) ...[StatusTicks(last!.status, size: 14), const SizedBox(width: 4)],
          Expanded(child: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (last != null) Text(formatChatTime(context, last.createdAt), style: Theme.of(context).textTheme.labelSmall),
          if (conv.unreadCount > 0) ...[
            const SizedBox(height: 4),
            Badge(label: Text('${conv.unreadCount}')),
          ],
        ],
      ),
      onTap: () => context.push(Routes.chatOf(conv.id)),
    );
  }
}

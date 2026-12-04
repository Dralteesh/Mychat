import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../domain/conversation_ids.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/user.dart';
import '../../l10n/gen/app_localizations.dart';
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
      body: convs.when(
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
    final peerId = ConversationIds.otherMember(conv.memberIds, me);
    final name = peerId == null ? '…' : peerLabel(ref.watch(userProvider(peerId)));
    final last = conv.lastMessage;
    final mine = last != null && last.senderId == me;
    final preview = last == null ? '' : messagePreview(l, last);

    return ListTile(
      leading: CircleAvatar(child: Text(name.characters.first)),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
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

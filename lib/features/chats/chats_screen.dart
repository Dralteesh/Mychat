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
import 'chat_search.dart';
import 'draft_providers.dart';
import 'message_preview.dart';

/// اسم الطرف الآخر في محادثة فردية (الاسم ثم الهاتف ثم نقاط أثناء التحميل).
String peerLabel(AsyncValue<AppUser?> user) {
  final u = user.valueOrNull;
  if (u == null) return '…';
  final name = u.displayName.trim();
  return name.isNotEmpty ? name : u.phone;
}

class ChatsScreen extends ConsumerStatefulWidget {
  const ChatsScreen({super.key});

  @override
  ConsumerState<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends ConsumerState<ChatsScreen> {
  final _query = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _query.clear();
    setState(() => _searching = false);
  }

  /// صفوف البحث: الاسم المعروض والهاتف ونص آخر رسالة لكل محادثة.
  List<ChatSearchEntry> _entries(List<Conversation> list, String me, AppLocalizations l) {
    return [
      for (final c in list)
        () {
          final isGroup = c.kind == ConversationKind.group;
          final peerId = isGroup ? null : ConversationIds.otherMember(c.memberIds, me);
          final user = peerId == null ? null : ref.watch(userProvider(peerId));
          return ChatSearchEntry(
            conversation: c,
            name: isGroup ? (c.title ?? '') : (user == null ? '' : peerLabel(user)),
            phone: user?.valueOrNull?.phone ?? '',
            preview: c.lastMessage == null ? '' : messagePreview(l, c.lastMessage!),
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ChatSearchStrings.of(Localizations.localeOf(context).languageCode);
    final convs = ref.watch(conversationsProvider);
    final drafts = ref.watch(draftsProvider).valueOrNull ?? const <String, String>{};
    final me = ref.watch(myUidProvider) ?? '';
    final query = _query.text;

    return Scaffold(
      appBar: AppBar(
        leading: _searching ? IconButton(tooltip: s.close, icon: const Icon(Icons.arrow_back), onPressed: _closeSearch) : null,
        title: _searching
            ? TextField(
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(hintText: s.hint, border: InputBorder.none),
                onChanged: (_) => setState(() {}),
              )
            : Text(l.chats),
        actions: _searching
            ? [
                if (query.isNotEmpty)
                  IconButton(
                    tooltip: s.clear,
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _query.clear();
                      setState(() {});
                    },
                  ),
              ]
            : [
                IconButton(
                  tooltip: s.search,
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() => _searching = true),
                ),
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
      floatingActionButton: _searching
          ? null
          : FloatingActionButton(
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
              data: (list) {
                if (list.isEmpty) {
                  return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(l.noChats, textAlign: TextAlign.center)));
                }
                final shown = _searching && query.trim().isNotEmpty
                    ? searchChats(_entries(list, me, l), query).map((e) => e.conversation).toList()
                    : list;
                if (shown.isEmpty) {
                  return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(s.noResults, textAlign: TextAlign.center)));
                }
                return ListView.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                  itemBuilder: (_, i) => _ConversationTile(shown[i], draft: drafts[shown[i].id]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationTile extends ConsumerWidget {
  const _ConversationTile(this.conv, {this.draft});

  final Conversation conv;

  /// مسودة غير مرسلة لهذه المحادثة (تحلّ محل آخر رسالة في السطر الثاني).
  final String? draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final me = ref.watch(myUidProvider) ?? '';
    final isGroup = conv.kind == ConversationKind.group;
    final peerId = isGroup ? null : ConversationIds.otherMember(conv.memberIds, me);
    final name = isGroup
        ? ((conv.title ?? '').isEmpty ? '…' : conv.title!)
        : (peerId == null ? '…' : peerLabel(ref.watch(userProvider(peerId))));
    final last = conv.lastMessage;
    final hasDraft = draft != null && draft!.trim().isNotEmpty;
    // سجل المكالمة رسالة نظام: بلا علامات حالة.
    final mine = !hasDraft && last != null && last.senderId == me && last.type != MessageType.call;
    final preview = last == null ? '' : messagePreview(l, last);
    final draftLabel = ChatSearchStrings.of(Localizations.localeOf(context).languageCode).draft;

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
          Expanded(
            child: hasDraft
                ? Text.rich(
                    TextSpan(children: [
                      TextSpan(text: draftLabel, style: TextStyle(color: scheme.error)),
                      TextSpan(text: draft!.replaceAll('\n', ' ')),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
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

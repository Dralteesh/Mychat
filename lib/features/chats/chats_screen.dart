import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/state_views.dart';
import '../../domain/conversation_ids.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/entities/user.dart';
import '../../l10n/gen/app_localizations.dart';
import '../connectivity/connection_banner.dart';
import 'chat_format.dart';
import 'chat_list_order.dart';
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
  bool _showArchived = false;

  /// محادثات مخفية مؤقتًا بانتظار انتهاء مهلة «تراجع» ثم تُحذف محليًا.
  final _pendingDelete = <String>{};

  /// مدة بقاء إشعار «تراجع» قبل التنفيذ الفعلي.
  static const _undoWindow = Duration(seconds: 4);

  /// مؤقتات إغلاق إشعارات «تراجع» الجارية (تُلغى عند التخلص من الشاشة).
  final _undoTimers = <Timer>{};

  /// حذف محادثات بانتظار انتهاء مهلة التراجع: مؤقّت التنفيذ ودالة التنفيذ (تُستدعى فورًا عند مغادرة الشاشة).
  /// التنفيذ مستقل عن حياة الإشعار نفسه، فلا يتعلّق بتوقيت إغلاقه ولا باستبداله بإشعار آخر.
  final _pendingCommits = <String, ({Timer timer, Future<void> Function() finalize})>{};

  @override
  void dispose() {
    for (final t in _undoTimers) {
      t.cancel();
    }
    _undoTimers.clear();
    // مغادرة الشاشة تُنهي مهلة التراجع: تُنفَّذ الحذوفات المعلّقة فورًا بدل ضياعها.
    for (final p in _pendingCommits.values) {
      p.timer.cancel();
      unawaited(p.finalize());
    }
    _pendingCommits.clear();
    _query.dispose();
    super.dispose();
  }

  /// يعرض إشعارًا بإجراء «تراجع» ويغلقه بعد [_undoWindow].
  /// SnackBar الذي له إجراء لا يُغلق تلقائيًا في Flutter الحديث (persist افتراضيًا)،
  /// وكان ذلك يُبقي المحادثة مخفية ولا يحذفها. الإغلاق الصريح يجعل السلوك ثابتًا عبر الإصدارات.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _showUndoSnack(ScaffoldMessengerState messenger, SnackBar bar) {
    final controller = messenger.showSnackBar(bar);
    var closed = false;
    late final Timer timer;
    timer = Timer(_undoWindow, () {
      _undoTimers.remove(timer);
      // hideCurrentSnackBar آمن حتى لو كان الإشعار يُغلق الآن (بعكس controller.close الذي يتحقق بـassert).
      if (!closed) messenger.hideCurrentSnackBar();
    });
    _undoTimers.add(timer);
    controller.closed.whenComplete(() {
      closed = true;
      timer.cancel();
      _undoTimers.remove(timer);
    });
    return controller;
  }

  /// حذف محادثة فردية لهذا الجهاز فقط مع «تراجع». تُخفى فورًا، وتُحذف فعليًا بعد [_undoWindow]
  /// ما لم يضغط المستخدم «تراجع».
  void _deleteWithUndo(Conversation c) {
    final store = ref.read(chatLocalStoreProvider);
    final s = ChatListStrings.of(Localizations.localeOf(context).languageCode);
    setState(() => _pendingDelete.add(c.id));
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    Future<void> finalize() => store.deleteConversation(c.id);

    Future<void> commit() async {
      _pendingCommits.remove(c.id);
      await finalize();
      if (mounted) setState(() => _pendingDelete.remove(c.id));
    }

    _pendingCommits[c.id] = (timer: Timer(_undoWindow, commit), finalize: finalize);

    _showUndoSnack(
      messenger,
      SnackBar(
        content: Text(s.deleted),
        action: SnackBarAction(
          label: s.undo,
          onPressed: () {
            _pendingCommits.remove(c.id)?.timer.cancel();
            if (mounted) setState(() => _pendingDelete.remove(c.id));
          },
        ),
      ),
    );
  }

  /// خيارات المحادثة (ضغط مطوّل): تثبيت وأرشفة، محليان لهذا الجهاز.
  Future<void> _organize(Conversation c, List<Conversation> all) async {
    final store = ref.read(chatLocalStoreProvider);
    final o = ChatOrganizeStrings.of(Localizations.localeOf(context).languageCode);
    final choice = await showAppActionSheet<String>(
      context,
      actions: [
        if (!c.isArchived)
          AppSheetAction(value: 'pin', label: c.isPinned ? o.unpin : o.pin, icon: c.isPinned ? Icons.push_pin : Icons.push_pin_outlined),
        AppSheetAction(value: 'archive', label: c.isArchived ? o.unarchive : o.archive, icon: c.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
      ],
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (choice == 'pin') {
      if (!c.isPinned && !canPinAnother(all)) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(o.pinLimit)));
        return;
      }
      await store.setPinned(c.id, !c.isPinned);
    } else if (c.isArchived) {
      await store.setArchived(c.id, false);
    } else {
      // الأرشفة تفكّ التثبيت كي لا تعود المحادثة مثبّتة عند إلغاء الأرشفة.
      await store.setArchived(c.id, true);
      if (c.isPinned) await store.setPinned(c.id, false);
      messenger.hideCurrentSnackBar();
      _showUndoSnack(
        messenger,
        SnackBar(
          content: Text(o.archivedDone),
          action: SnackBarAction(label: o.undo, onPressed: () => store.setArchived(c.id, false)),
        ),
      );
    }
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
        leading: _searching
            ? IconButton(tooltip: s.close, icon: const Icon(Icons.arrow_back), onPressed: _closeSearch)
            : _showArchived
                ? IconButton(tooltip: s.close, icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _showArchived = false))
                : null,
        title: _searching
            ? TextField(
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(hintText: s.hint, border: InputBorder.none),
                onChanged: (_) => setState(() {}),
              )
            : Text(_showArchived ? ChatOrganizeStrings.of(Localizations.localeOf(context).languageCode).archivedTitle : l.chats),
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
              loading: () => const AppSkeletonList(),
              error: (_, __) => AppErrorState(message: l.errUnknown, onRetry: () => ref.invalidate(conversationsProvider)),
              data: (list) {
                final o = ChatOrganizeStrings.of(Localizations.localeOf(context).languageCode);
                final base = _showArchived ? archivedChatList(list) : mainChatList(list);
                final visible = base.where((c) => !_pendingDelete.contains(c.id)).toList();
                final archivedCount = archivedChatList(list).where((c) => !_pendingDelete.contains(c.id)).length;
                final showHeader = !_showArchived && !_searching && archivedCount > 0;
                final searching = _searching && query.trim().isNotEmpty;
                final shown = searching ? searchChats(_entries(visible, me, l), query).map((e) => e.conversation).toList() : visible;
                if (shown.isEmpty && !showHeader) {
                  if (searching) return AppEmptyState(icon: Icons.search_off, title: s.noResults);
                  if (_showArchived) return AppEmptyState(icon: Icons.archive_outlined, title: o.noArchived);
                  return AppEmptyState(
                    icon: Icons.chat_bubble_outline,
                    title: l.noChats,
                    actionLabel: l.newChat,
                    onAction: () => context.push(Routes.newChat),
                  );
                }
                final headerCount = showHeader ? 1 : 0;
                return ListView.separated(
                  itemCount: shown.length + headerCount,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                  itemBuilder: (_, i) {
                    if (showHeader && i == 0) {
                      return ListTile(
                        leading: const Icon(Icons.archive_outlined),
                        title: Text(o.archivedCount(archivedCount)),
                        onTap: () => setState(() => _showArchived = true),
                      );
                    }
                    final c = shown[i - headerCount];
                    final tile = _ConversationTile(c, draft: drafts[c.id], onLongPress: () => _organize(c, list));
                    // الجماعية تُغادَر من شاشة المجموعة؛ السحب للمحادثات الفردية فقط.
                    if (c.kind == ConversationKind.group) return tile;
                    return Dismissible(
                      key: ValueKey('conv-${c.id}'),
                      background: const _SwipeDeleteBackground(alignStart: true),
                      secondaryBackground: const _SwipeDeleteBackground(alignStart: false),
                      onDismissed: (_) => _deleteWithUndo(c),
                      child: tile,
                    );
                  },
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
  const _ConversationTile(this.conv, {this.draft, this.onLongPress});

  final VoidCallback? onLongPress;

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
          if (conv.isPinned) const Padding(padding: EdgeInsetsDirectional.only(start: 4), child: Icon(Icons.push_pin, size: 16)),
          if (conv.isMuted) const Padding(padding: EdgeInsetsDirectional.only(start: 4), child: Icon(Icons.notifications_off_outlined, size: 16)),
        ],
      ),
      subtitle: Row(
        children: [
          if (mine) ...[StatusTicks(last!.status, size: 14, transport: last!.transport), const SizedBox(width: 4)],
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
      onLongPress: onLongPress,
    );
  }
}

/// خلفية السحب للحذف.
class _SwipeDeleteBackground extends StatelessWidget {
  const _SwipeDeleteBackground({required this.alignStart});

  final bool alignStart;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.error,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      alignment: alignStart ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Icon(Icons.delete_outline, color: scheme.onError),
    );
  }
}

/// نصوص قائمة المحادثات (تُنقل إلى arb لاحقًا).
class ChatListStrings {
  const ChatListStrings._(this.ar);
  factory ChatListStrings.of(String languageCode) => ChatListStrings._(languageCode == 'ar');
  final bool ar;

  String get deleted => ar ? 'حُذفت المحادثة من هذا الجهاز' : 'Chat deleted from this device';
  String get undo => ar ? 'تراجع' : 'Undo';
}

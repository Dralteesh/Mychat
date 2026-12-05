import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/permissions/permission_rationale.dart';
import '../../core/providers.dart' show sharedPrefsProvider;
import '../../core/router/routes.dart';
import '../../core/widgets/state_views.dart';
import '../../domain/call_log.dart';
import '../../domain/conversation_ids.dart';
import '../../domain/entities/call.dart';
import '../../domain/entities/message.dart';
import '../../l10n/gen/app_localizations.dart';
import '../chats/call_log_label.dart';
import '../chats/chat_format.dart';
import '../chats/chat_providers.dart';
import '../chats/chats_screen.dart' show peerLabel;
import 'call_providers.dart';

/// سجل المكالمات: كل مكالمات هذا الجهاز (صادرة/واردة/فائتة) من المحادثات الفردية.
/// الضغط على سجل يفتح المحادثة، وأيقونة الهاتف/الكاميرا تعيد الاتصال بالنوع نفسه.
class CallHistoryScreen extends ConsumerWidget {
  const CallHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final logs = ref.watch(callLogsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.callHistory)),
      body: logs.when(
        loading: () => const AppSkeletonList(),
        error: (_, __) => AppErrorState(message: l.errUnknown, onRetry: () => ref.invalidate(callLogsProvider)),
        data: (items) => items.isEmpty
            ? AppEmptyState(icon: Icons.call_outlined, title: l.noCalls)
            : ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) => _CallHistoryTile(message: items[i]),
              ),
      ),
    );
  }
}

class _CallHistoryTile extends ConsumerWidget {
  const _CallHistoryTile({required this.message});

  final Message message;

  Future<void> _callBack(BuildContext context, WidgetRef ref, String peerId, CallType type) async {
    final controller = ref.read(callControllerProvider);
    if (controller == null) return;
    final proceed = await confirmCallRationales(context, PrefsRationaleSeenStore(ref.read(sharedPrefsProvider)), video: type == CallType.video);
    if (!proceed || !context.mounted) return;
    final ok = await controller.startCall(peerId, type);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).callFailed)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final me = ref.watch(myUidProvider) ?? '';
    final conv = ref.watch(conversationProvider(message.conversationId)).valueOrNull;
    final peerId = conv == null ? null : ConversationIds.otherMember(conv.memberIds, me);
    final name = peerId == null ? '…' : peerLabel(ref.watch(userProvider(peerId)));

    final entry = CallLogEntry.decode(message.body);
    final bad = entry == null || entry.outcome != CallLogOutcome.completed;
    final color = bad ? scheme.error : scheme.onSurfaceVariant;
    final IconData icon = switch (entry) {
      null => Icons.call_end,
      CallLogEntry(outcome: CallLogOutcome.completed, outgoing: true) => Icons.call_made,
      CallLogEntry(outcome: CallLogOutcome.completed) => Icons.call_received,
      CallLogEntry(outcome: CallLogOutcome.missed) => Icons.call_missed,
      _ => Icons.call_end,
    };
    final video = entry?.type == CallType.video;
    final canCall = peerId != null && ref.watch(callControllerProvider) != null;

    return ListTile(
      leading: CircleAvatar(child: Text(name.characters.first)),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Flexible(child: Text(callLogLabel(l, message.body), style: TextStyle(color: color))),
          const SizedBox(width: 8),
          Text(formatChatTime(context, message.createdAt), style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
      trailing: canCall
          ? IconButton(
              tooltip: video ? l.callBackVideo : l.callBackAudio,
              icon: Icon(video ? Icons.videocam_outlined : Icons.call_outlined),
              onPressed: () => _callBack(context, ref, peerId, video ? CallType.video : CallType.audio),
            )
          : null,
      onTap: () => context.push(Routes.chatOf(message.conversationId)),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/group_rules.dart';
import '../../l10n/gen/app_localizations.dart';
import '../chats/chat_providers.dart';
import '../chats/chats_screen.dart' show peerLabel;
import 'group_error_text.dart';
import 'group_info_controller.dart';

class GroupInfoScreen extends ConsumerStatefulWidget {
  const GroupInfoScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends ConsumerState<GroupInfoScreen> {
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  GroupInfoController get _ctrl => ref.read(groupInfoControllerProvider(widget.groupId).notifier);

  /// ينفّذ عملية ويعرض خطأها (إن وُجد) في شريط سفلي. يعيد نجاحها.
  Future<bool> _act(Future<bool> Function() op) async {
    final ok = await op();
    if (!mounted) return ok;
    final err = ref.read(groupInfoControllerProvider(widget.groupId)).error;
    if (!ok && err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(groupErrorText(AppLocalizations.of(context), err))));
    }
    return ok;
  }

  Future<void> _add(Conversation conv) async {
    final ok = await _act(() => _ctrl.addByPhone(_phone.text, currentMembers: conv.memberIds.toSet()));
    if (ok) _phone.clear();
  }

  Future<void> _rename(Conversation conv) async {
    final l = AppLocalizations.of(context);
    final c = TextEditingController(text: conv.title ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.rename),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: GroupRules.titleMax,
          decoration: InputDecoration(labelText: l.groupName),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.save)),
        ],
      ),
    );
    c.dispose();
    if (value != null) await _act(() => _ctrl.rename(value));
  }

  Future<void> _leave() async {
    final l = AppLocalizations.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.leaveGroup),
        content: Text(l.leaveGroupConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.leaveGroup)),
        ],
      ),
    );
    if (sure != true) return;
    final ok = await _act(_ctrl.leave);
    if (ok && mounted) context.go(Routes.chats);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final me = ref.watch(myUidProvider) ?? '';
    final conv = ref.watch(conversationLiveProvider(widget.groupId)).valueOrNull;
    final busy = ref.watch(groupInfoControllerProvider(widget.groupId)).busy;

    if (conv == null || conv.kind != ConversationKind.group) {
      return Scaffold(appBar: AppBar(title: Text(l.groupInfo)), body: Center(child: Text(l.errNotInGroup)));
    }
    final isAdmin = conv.adminIds.contains(me);

    return Scaffold(
      appBar: AppBar(title: Text(l.groupInfo)),
      body: SafeArea(
        child: ListView(
          children: [
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.group)),
              title: Text(conv.title ?? '…'),
              subtitle: Text(l.membersCount(conv.memberIds.length)),
              trailing: isAdmin
                  ? IconButton(tooltip: l.rename, icon: const Icon(Icons.edit_outlined), onPressed: busy ? null : () => _rename(conv))
                  : null,
            ),
            if (isAdmin)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _phone,
                        enabled: !busy,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(labelText: l.addMember, helperText: l.phoneHelper),
                        onSubmitted: (_) => _add(conv),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: IconButton.filledTonal(
                        tooltip: l.addMember,
                        icon: const Icon(Icons.person_add_alt),
                        onPressed: busy ? null : () => _add(conv),
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(),
            for (final uid in conv.memberIds)
              _MemberTile(
                uid: uid,
                isMe: uid == me,
                isAdminMember: conv.adminIds.contains(uid),
                canManage: isAdmin && uid != me && !busy,
                onPromote: () => _act(() => _ctrl.promote(uid)),
                onDemote: () => _act(() => _ctrl.demote(uid)),
                onRemove: () => _act(() => _ctrl.remove(uid)),
              ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.exit_to_app, color: Theme.of(context).colorScheme.error),
              title: Text(l.leaveGroup, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              enabled: !busy,
              onTap: _leave,
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({
    required this.uid,
    required this.isMe,
    required this.isAdminMember,
    required this.canManage,
    required this.onPromote,
    required this.onDemote,
    required this.onRemove,
  });

  final String uid;
  final bool isMe;
  final bool isAdminMember;
  final bool canManage;
  final VoidCallback onPromote;
  final VoidCallback onDemote;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final name = isMe ? l.youLabel : peerLabel(ref.watch(userProvider(uid)));
    return ListTile(
      leading: CircleAvatar(child: Text(name.characters.first)),
      title: Text(name),
      subtitle: isAdminMember ? Text(l.adminLabel) : null,
      trailing: canManage
          ? PopupMenuButton<String>(
              onSelected: (v) {
                switch (v) {
                  case 'promote':
                    onPromote();
                  case 'demote':
                    onDemote();
                  case 'remove':
                    onRemove();
                }
              },
              itemBuilder: (_) => [
                if (isAdminMember)
                  PopupMenuItem(value: 'demote', child: Text(l.removeAdmin))
                else
                  PopupMenuItem(value: 'promote', child: Text(l.makeAdmin)),
                PopupMenuItem(value: 'remove', child: Text(l.removeFromGroup)),
              ],
            )
          : null,
    );
  }
}

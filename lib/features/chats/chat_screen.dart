import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/permissions/permission_rationale.dart';
import '../../core/providers.dart' show sharedPrefsProvider;
import '../../core/router/routes.dart';
import '../../domain/entities/call.dart';
import '../../domain/conversation_ids.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/media_rules.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/sync/chat_service.dart';
import '../../services/sync/sync_engine.dart';
import '../calls/call_providers.dart';
import 'attachment_views.dart';
import 'call_log_tile.dart';
import 'chat_format.dart';
import 'date_separator.dart';
import 'draft_autosaver.dart';
import 'draft_providers.dart';
import 'message_actions.dart';
import 'scroll_to_latest.dart';
import 'chat_providers.dart';
import 'chats_screen.dart' show peerLabel;
import '../push/push_providers.dart' show muteServiceProvider;
import 'composer_actions.dart';
import 'message_preview.dart';

enum _AttachKind { photo, video, file, location }

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _actions = ComposerActions();
  final _scroll = ScrollController();
  final _newCounter = NewMessageCounter();
  bool _away = false;
  DraftAutosaver? _draft;
  SyncEngine? _engine;

  Message? _replyTo;
  VoiceRecorder? _recorder;
  Timer? _ticker;
  int _elapsedMs = 0;

  @override
  void initState() {
    super.initState();
    // نحتفظ بالمرجع لاستخدامه في dispose دون ref.
    _engine = ref.read(syncEngineProvider);
    _engine?.setActiveConversation(widget.conversationId);
    _engine?.markRead(widget.conversationId);
    _scroll.addListener(_onScroll);
    _draft = DraftAutosaver(store: ref.read(draftStoreProvider), conversationId: widget.conversationId);
    _draft!.restore().then((text) {
      // لا نكتب فوق ما بدأ المستخدم يكتبه قبل وصول المسودة.
      if (!mounted || text == null || _input.text.isNotEmpty) return;
      _input.text = text;
      _input.selection = TextSelection.collapsed(offset: text.length);
    });
    _input.addListener(() => _draft?.onChanged(_input.text));
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final away = isAwayFromLatest(_scroll.offset);
    if (away == _away) return;
    if (!away) _newCounter.reset();
    setState(() => _away = away);
  }

  void _jumpToLatest() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _engine?.setActiveConversation(null);
    _ticker?.cancel();
    final r = _recorder;
    if (r != null) {
      unawaited(() async {
        await r.cancel();
        await r.dispose();
      }());
    }
    _draft?.flush();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // ── النص ──

  Future<void> _send(ChatService? chats) async {
    final text = _input.text;
    if (chats == null || text.trim().isEmpty) return;
    final replyId = _replyTo?.id;
    _input.clear();
    await _draft?.clear();
    setState(() => _replyTo = null);
    await chats.sendText(widget.conversationId, text, replyToId: replyId);
  }

  // ── المرفقات ──

  Future<void> _attach(ChatService? chats) async {
    final l = AppLocalizations.of(context);
    if (chats == null) {
      _snack(l.mediaNeedsOnline);
      return;
    }
    final choice = await showModalBottomSheet<_AttachKind>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: Text(l.pickPhoto),
              onTap: () => Navigator.pop(ctx, _AttachKind.photo),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: Text(l.pickVideo),
              onTap: () => Navigator.pop(ctx, _AttachKind.video),
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: Text(l.pickFile),
              onTap: () => Navigator.pop(ctx, _AttachKind.file),
            ),
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: Text(l.shareLocation),
              onTap: () => Navigator.pop(ctx, _AttachKind.location),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    switch (choice) {
      case _AttachKind.photo:
        await _sendPicked(chats, await _actions.pickImage());
      case _AttachKind.video:
        await _sendPicked(chats, await _actions.pickVideo());
      case _AttachKind.file:
        await _sendPicked(chats, await _actions.pickFile());
      case _AttachKind.location:
        await _sendLocation(chats);
    }
  }

  Future<void> _sendPicked(ChatService chats, PickedMedia? picked) async {
    if (picked == null) return;
    final l = AppLocalizations.of(context);
    final size = await File(picked.path).length();
    if (size > MediaRules.maxBytes) {
      _snack(l.mediaTooLarge(MediaRules.maxBytes ~/ (1024 * 1024)));
      return;
    }
    final sent = await chats.sendFile(
      widget.conversationId,
      sourcePath: picked.path,
      type: picked.type,
      fileName: picked.name,
      mimeType: picked.mime,
      width: picked.width,
      height: picked.height,
      replyToId: _replyTo?.id,
    );
    if (!mounted) return;
    if (sent == null) {
      _snack(l.errUnknown);
    } else {
      setState(() => _replyTo = null);
    }
  }

  Future<void> _sendLocation(ChatService chats) async {
    final l = AppLocalizations.of(context);
    // شرح مرة واحدة قبل طلب النظام لإذن الموقع.
    final proceed = await confirmRationale(context, RationaleKind.location, PrefsRationaleSeenStore(ref.read(sharedPrefsProvider)));
    if (!proceed || !mounted) return;
    try {
      final pos = await _actions.currentLocation();
      final sent = await chats.sendLocation(widget.conversationId, pos.lat, pos.lng, replyToId: _replyTo?.id);
      if (!mounted) return;
      if (sent != null) setState(() => _replyTo = null);
    } on LocationUnavailable catch (e) {
      _snack(e.permissionDenied ? l.locationPermission : l.locationUnavailable);
    }
  }

  // ── الرسائل الصوتية ──

  Future<void> _startRecording(ChatService? chats) async {
    final l = AppLocalizations.of(context);
    if (chats == null) {
      _snack(l.mediaNeedsOnline);
      return;
    }
    final r = VoiceRecorder();
    final ok = await r.start();
    if (!ok) {
      await r.dispose();
      _snack(l.micPermission);
      return;
    }
    if (!mounted) {
      await r.cancel();
      await r.dispose();
      return;
    }
    setState(() {
      _recorder = r;
      _elapsedMs = 0;
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _elapsedMs = r.elapsedMs);
    });
  }

  Future<void> _finishRecording(ChatService? chats, {required bool send}) async {
    final r = _recorder;
    if (r == null) return;
    _ticker?.cancel();
    setState(() => _recorder = null);
    if (!send || chats == null) {
      await r.cancel();
      await r.dispose();
      return;
    }
    final res = await r.stop();
    await r.dispose();
    if (res == null) return;
    if (res.durationMs < 500) {
      VoiceRecorder.deleteQuietly(res.path);
      return;
    }
    final sent = await chats.sendFile(
      widget.conversationId,
      sourcePath: res.path,
      type: MessageType.audio,
      mimeType: 'audio/mp4',
      durationMs: res.durationMs,
      replyToId: _replyTo?.id,
    );
    VoiceRecorder.deleteQuietly(res.path); // النسخة الدائمة أُنشئت داخل sendFile
    if (!mounted) return;
    if (sent == null) {
      _snack(AppLocalizations.of(context).errUnknown);
    } else {
      setState(() => _replyTo = null);
    }
  }

  /// الكتم يُكتب في السحابة (والحالة المحلية تتبعها)، فلا ننتظر الشبكة.
  void _toggleMute(bool currentlyMuted) {
    final service = ref.read(muteServiceProvider);
    if (service == null) return;
    final l = AppLocalizations.of(context);
    unawaited(service.setMuted(widget.conversationId, !currentlyMuted).then((ok) {
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.errMute)));
      }
    }));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(currentlyMuted ? l.chatUnmuted : l.chatMuted)));
  }

  /// «حذف لدي»: محلي لهذا الجهاز فقط (انظر ChatLocalStore.deleteMessage).
  Future<void> _deleteMessage(Message m) async {
    if (_replyTo?.id == m.id) setState(() => _replyTo = null);
    await ref.read(chatLocalStoreProvider).deleteMessage(m.id);
  }

  Future<void> _startCall(String peerId, CallType type) async {
    final controller = ref.read(callControllerProvider);
    if (controller == null) return;
    final proceed = await confirmCallRationales(context, PrefsRationaleSeenStore(ref.read(sharedPrefsProvider)), video: type == CallType.video);
    if (!proceed || !mounted) return;
    final ok = await controller.startCall(peerId, type);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).callFailed)));
    }
  }

  // ── البناء ──

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final me = ref.watch(myUidProvider) ?? '';
    final chats = ref.watch(chatServiceProvider);
    final conv = ref.watch(conversationLiveProvider(widget.conversationId)).valueOrNull;
    final isGroup = conv?.kind == ConversationKind.group;
    final peerId = (conv == null || isGroup) ? null : ConversationIds.otherMember(conv.memberIds, me);
    final title = isGroup
        ? ((conv!.title ?? '').isEmpty ? '…' : conv.title!)
        : (peerId == null ? '…' : peerLabel(ref.watch(userProvider(peerId))));
    final messages = ref.watch(messagesProvider(widget.conversationId)).valueOrNull ?? const <Message>[];
    ref.listen(messagesProvider(widget.conversationId), (_, next) {
      final list = next.valueOrNull;
      if (list == null) return;
      final jump = _newCounter.onMessages([for (final m in list) MsgRef(m.id, m.senderId)], me: me, away: _away);
      if (jump) WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToLatest());
      if (mounted) setState(() {});
    });
    final byId = {for (final m in messages) m.id: m};
    final canCall = peerId != null && ref.watch(callControllerProvider) != null;

    return Scaffold(
      appBar: AppBar(
        title: isGroup
            ? InkWell(
                onTap: () => context.push(Routes.groupInfoOf(widget.conversationId)),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(title)),
              )
            : Text(title),
        actions: [
          if (canCall)
            IconButton(
              tooltip: l.callStart,
              icon: const Icon(Icons.call),
              onPressed: () => _startCall(peerId!, CallType.audio),
            ),
          if (canCall)
            IconButton(
              tooltip: l.callStartVideo,
              icon: const Icon(Icons.videocam),
              onPressed: () => _startCall(peerId!, CallType.video),
            ),
          if (conv != null)
            IconButton(
              tooltip: conv.isMuted ? l.unmuteChat : l.muteChat,
              icon: Icon(conv.isMuted ? Icons.notifications_off_outlined : Icons.notifications_none),
              onPressed: () => _toggleMute(conv.isMuted),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? Center(child: Text(l.noMessages))
                : Stack(
                    children: [
                      ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: messages.length,
                    itemBuilder: (_, i) {
                      final m = messages[messages.length - 1 - i];
                      final older = i + 1 < messages.length ? messages[messages.length - 2 - i] : null;
                      return WithDateHeader(
                        current: m.createdAt,
                        older: older?.createdAt,
                        child: _Bubble(
                        message: m,
                        mine: m.senderId == me,
                        showSender: isGroup,
                        replied: m.replyToId == null ? null : byId[m.replyToId],
                        onRetry: m.status == MessageStatus.failed ? () => chats?.retry(m.id) : null,
                        onReply: () => setState(() => _replyTo = m),
                        onDelete: () => _deleteMessage(m),
                        ),
                      );
                    },
                  ),
                      PositionedDirectional(
                        end: 12,
                        bottom: 12,
                        child: ScrollToLatestButton(visible: _away, count: _newCounter.pending, onPressed: _jumpToLatest),
                      ),
                    ],
                  ),
          ),
          if (_replyTo != null)
            _ReplyBar(message: _replyTo!, onClose: () => setState(() => _replyTo = null)),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
              child: _recorder != null ? _recordingRow(l, chats) : _inputRow(l, chats),
            ),
          ),
        ],
      ),
    );
  }

  Widget _recordingRow(AppLocalizations l, ChatService? chats) {
    return Row(
      children: [
        IconButton(
          tooltip: l.cancel,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _finishRecording(chats, send: false),
        ),
        const Icon(Icons.fiber_manual_record, color: Colors.red, size: 14),
        const SizedBox(width: 6),
        Expanded(child: Text(MediaRules.formatDuration(_elapsedMs))),
        IconButton.filled(
          tooltip: l.stopAndSend,
          icon: const Icon(Icons.send),
          onPressed: () => _finishRecording(chats, send: true),
        ),
      ],
    );
  }

  Widget _inputRow(AppLocalizations l, ChatService? chats) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        IconButton(
          tooltip: l.attach,
          icon: const Icon(Icons.attach_file),
          onPressed: () => _attach(chats),
        ),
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
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _input,
          builder: (_, value, __) {
            final hasText = value.text.trim().isNotEmpty;
            return hasText
                ? IconButton.filled(
                    tooltip: l.send,
                    icon: const Icon(Icons.send),
                    onPressed: chats == null ? null : () => _send(chats),
                  )
                : IconButton.filled(
                    tooltip: l.recordVoice,
                    icon: const Icon(Icons.mic),
                    onPressed: () => _startRecording(chats),
                  );
          },
        ),
      ],
    );
  }
}

class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.message, required this.onClose});

  final Message message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 4, 6),
      child: Row(
        children: [
          Container(width: 3, height: 32, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.replyingTo, style: Theme.of(context).textTheme.labelSmall),
                Text(messagePreview(l, message), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          IconButton(tooltip: l.cancel, icon: const Icon(Icons.close), onPressed: onClose),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.onReply,
    this.onDelete,
    this.showSender = false,
    this.replied,
    this.onRetry,
  });

  final Message message;
  final bool mine;

  /// اسم المرسل فوق الرسالة (المجموعات، للواردة فقط).
  final bool showSender;
  final Message? replied;
  final VoidCallback onReply;
  final Future<void> Function()? onDelete;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (message.type == MessageType.call) return CallLogTile(message: message);
    final body = message.body;
    final undecryptable = body == null;
    final isText = message.type == MessageType.text;
    final bg = mine ? scheme.primaryContainer : scheme.surfaceContainerHighest;

    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onTap: onRetry,
        onLongPress: () => showMessageActions(context, message: message, onReply: onReply, onDelete: onDelete),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showSender && !mine) _SenderName(message.senderId),
              if (replied != null) _Quote(replied!),
              if (!undecryptable && !isText)
                for (final a in message.attachments)
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: AttachmentView(attachment: a)),
              if (body == null)
                Text(l.cannotDecrypt, style: const TextStyle(fontStyle: FontStyle.italic))
              else if (isText || body.isNotEmpty)
                Text(body),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatChatTime(context, message.createdAt), style: Theme.of(context).textTheme.labelSmall),
                  if (mine) ...[const SizedBox(width: 4), StatusTicks(message.status, size: 14, transport: message.transport)],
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

class _SenderName extends ConsumerWidget {
  const _SenderName(this.uid);

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        peerLabel(ref.watch(userProvider(uid))),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote(this.message);

  final Message message;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsetsDirectional.only(start: 8, top: 2, bottom: 2),
      decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: scheme.primary, width: 3))),
      child: Text(messagePreview(l, message), maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}

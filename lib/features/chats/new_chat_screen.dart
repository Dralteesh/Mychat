import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../l10n/gen/app_localizations.dart';
import 'new_chat_controller.dart';

class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});

  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen> {
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final id = await ref.read(newChatControllerProvider.notifier).start(_phone.text);
    if (id != null && mounted) {
      // نستبدل هذه الشاشة بالمحادثة كي يعود "رجوع" إلى القائمة.
      context.pushReplacement(Routes.chatOf(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(newChatControllerProvider);
    final error = switch (state.error) {
      NewChatError.invalidPhone => l.errInvalidPhone,
      NewChatError.notFound => l.errUserNotFound,
      NewChatError.self => l.errChatWithSelf,
      NewChatError.network => l.errNetwork,
      NewChatError.unavailable => l.errUnavailable,
      null => null,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l.newChat)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            TextField(
              controller: _phone,
              enabled: !state.busy,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.phoneLabel, helperText: l.phoneHelper),
              onSubmitted: (_) => _start(),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: state.busy ? null : _start,
              child: state.busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l.startChat),
            ),
          ],
        ),
      ),
    );
  }
}

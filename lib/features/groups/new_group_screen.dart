import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../domain/group_rules.dart';
import '../../l10n/gen/app_localizations.dart';
import 'group_error_text.dart';
import 'new_group_controller.dart';

class NewGroupScreen extends ConsumerStatefulWidget {
  const NewGroupScreen({super.key});

  @override
  ConsumerState<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends ConsumerState<NewGroupScreen> {
  final _title = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final ctrl = ref.read(newGroupControllerProvider.notifier);
    await ctrl.addByPhone(_phone.text);
    if (!mounted) return;
    if (ref.read(newGroupControllerProvider).error == null) _phone.clear();
  }

  Future<void> _create() async {
    final id = await ref.read(newGroupControllerProvider.notifier).create(_title.text);
    if (id != null && mounted) context.pushReplacement(Routes.chatOf(id));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(newGroupControllerProvider);
    final error = state.error == null ? null : groupErrorText(l, state.error!);

    return Scaffold(
      appBar: AppBar(title: Text(l.newGroup)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            TextField(
              controller: _title,
              enabled: !state.busy,
              maxLength: GroupRules.titleMax,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: l.groupName),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _phone,
                    enabled: !state.busy,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: l.phoneLabel, helperText: l.phoneHelper),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: IconButton.filledTonal(
                    tooltip: l.addMember,
                    icon: const Icon(Icons.person_add_alt),
                    onPressed: state.busy ? null : _add,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(l.membersCount(state.members.length + 1), style: Theme.of(context).textTheme.labelLarge),
            for (final m in state.members)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text(_initial(m.displayName, m.phone))),
                title: Text(m.displayName.isEmpty ? m.phone : m.displayName),
                subtitle: Text(m.phone, textDirection: TextDirection.ltr),
                trailing: IconButton(
                  tooltip: l.removeFromGroup,
                  icon: const Icon(Icons.close),
                  onPressed: state.busy ? null : () => ref.read(newGroupControllerProvider.notifier).remove(m.uid),
                ),
              ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: state.busy ? null : _create,
              child: state.busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l.createGroup),
            ),
          ],
        ),
      ),
    );
  }
}

String _initial(String name, String fallback) {
  final s = name.trim().isEmpty ? fallback : name.trim();
  return s.characters.first;
}

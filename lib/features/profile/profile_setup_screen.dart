import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/validators/input_validators.dart';
import '../../l10n/gen/app_localizations.dart';
import 'profile_setup_controller.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _name = TextEditingController();
  final _about = TextEditingController();

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  Future<void> _prefill() async {
    final existing = await ref.read(profileSetupControllerProvider.notifier).loadExisting();
    if (!mounted || existing == null) return;
    if (_name.text.isEmpty) _name.text = existing.displayName;
    if (_about.text.isEmpty) _about.text = existing.about;
  }

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(profileSetupControllerProvider);
    final ctrl = ref.read(profileSetupControllerProvider.notifier);

    final errorText = switch (state.error) {
      ProfileError.invalidName => l.errInvalidName,
      ProfileError.notSignedIn => l.errUnknown,
      ProfileError.failed => l.errSaveFailed,
      null => null,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l.profile)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(l.profileIntro, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              enabled: !state.busy,
              maxLength: InputValidators.nameMax,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: l.nameLabel),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _about,
              enabled: !state.busy,
              maxLength: InputValidators.aboutMax,
              decoration: InputDecoration(labelText: l.aboutLabel),
            ),
            if (errorText != null) ...[
              const SizedBox(height: 8),
              Text(errorText, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: state.busy ? null : () => ctrl.submit(name: _name.text, about: _about.text),
              child: state.busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}

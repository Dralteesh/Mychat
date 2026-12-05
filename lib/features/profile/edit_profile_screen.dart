import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/feedback.dart';
import '../../domain/entities/user.dart';
import '../../domain/validators/input_validators.dart';
import '../../l10n/gen/app_localizations.dart';
import 'edit_profile_controller.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _name = TextEditingController();
  final _about = TextEditingController();
  AppUser? _user;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final user = await ref.read(editProfileControllerProvider.notifier).load();
    if (!mounted) return;
    setState(() {
      _user = user;
      _loading = false;
      if (user != null) {
        _name.text = user.displayName;
        _about.text = user.about;
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final ok = await ref.read(editProfileControllerProvider.notifier).save(name: _name.text, about: _about.text);
    if (!ok || !mounted) return;
    showAppSnack(context, l.profileSaved, kind: AppSnackKind.success);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(editProfileControllerProvider);
    final errorText = switch (state.error) {
      EditProfileError.invalidName => l.errInvalidName,
      EditProfileError.notSignedIn => l.errUnknown,
      EditProfileError.failed => l.errSaveFailed,
      null => null,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l.editProfile)),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _user == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(Gaps.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l.errNetwork, textAlign: TextAlign.center),
                          const SizedBox(height: Gaps.lg),
                          AppButton(label: l.retry, kind: AppButtonKind.secondary, onPressed: _load),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(Gaps.xl),
                    children: [
                      AppTextField(
                        controller: _name,
                        label: l.nameLabel,
                        enabled: !state.busy,
                        maxLength: InputValidators.nameMax,
                        showCounter: true,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: Gaps.md),
                      AppTextField(
                        controller: _about,
                        label: l.aboutLabel,
                        enabled: !state.busy,
                        maxLength: InputValidators.aboutMax,
                        showCounter: true,
                        minLines: 2,
                        maxLines: 4,
                        errorText: errorText,
                      ),
                      const SizedBox(height: Gaps.md),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.phone_outlined),
                        title: Text(_user!.phone, textDirection: TextDirection.ltr),
                        subtitle: Text(l.phoneReadOnly),
                      ),
                      const SizedBox(height: Gaps.lg),
                      AppButton(label: l.save, expand: true, loading: state.busy, onPressed: _save),
                    ],
                  ),
      ),
    );
  }
}

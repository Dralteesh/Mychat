import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/local/database_wipe.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/media/local_files.dart';
import '../../services/privacy/local_data_wiper.dart';
import '../identity/sign_key_providers.dart' show signingKeyServiceProvider;
import '../profile/profile_done_controller.dart';
import '../push/push_providers.dart';
import 'settings_controller.dart';
import 'sign_out_service.dart';

final signOutServiceProvider = Provider<SignOutService>((ref) {
  return SignOutService(
    unregisterDevice: () async => ref.read(deviceRegistrationProvider)?.unregister(),
    signOut: () => ref.read(authGatewayProvider).signOut(),
    wipeLocalData: LocalDataWiper(
      clearDatabase: () => clearAllTables(ref.read(databaseProvider)),
      clearKeys: () async {
        await ref.read(identityKeyServiceProvider).clear();
        await ref.read(signingKeyServiceProvider).clear();
      },
      clearFiles: IoLocalFiles.deleteAll,
      clearPrefs: () => ref.read(profileDoneProvider.notifier).clear(),
    ).wipe,
  );
});

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _system = 'system';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l.theme, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: ThemeMode.system, label: Text(l.themeSystem)),
              ButtonSegment(value: ThemeMode.light, label: Text(l.themeLight)),
              ButtonSegment(value: ThemeMode.dark, label: Text(l.themeDark)),
            ],
            selected: {settings.themeMode},
            onSelectionChanged: (s) => controller.setThemeMode(s.first),
          ),
          const SizedBox(height: 24),
          Text(l.language, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: _system, label: Text(l.languageSystem)),
              const ButtonSegment(value: 'ar', label: Text('العربية')),
              const ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {settings.locale?.languageCode ?? _system},
            onSelectionChanged: (s) => controller.setLocale(s.first == _system ? null : Locale(s.first)),
          ),
          const SizedBox(height: 32),
          const Divider(),
          ListTile(
            leading: Icon(Icons.logout, color: Theme.of(context).colorScheme.error),
            title: Text(l.signOut, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () => _confirmSignOut(context, ref, l),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref, AppLocalizations l) async {
    var wipe = true; // المسح هو الافتراضي: الأحوط لخصوصية جهاز يستعمله غيرك لاحقًا.
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l.signOut),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.signOutConfirm),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: wipe,
                onChanged: (v) => setState(() => wipe = v ?? false),
                title: Text(l.signOutWipe),
                subtitle: wipe ? Text(l.signOutWipeWarning) : null,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.signOut)),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      // بعد الخروج يعيد الموجّه التوجيه تلقائيًا إلى شاشة الدخول.
      await ref.read(signOutServiceProvider).signOut(wipe: wipe);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.errSignOut)));
    }
  }
}

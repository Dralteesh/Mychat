import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/providers.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../data/local/database_wipe.dart';
import '../../data/local/db_files.dart';
import '../../data/local/db_target.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/media/local_files.dart';
import '../../services/privacy/local_data_wiper.dart';
import '../identity/sign_key_providers.dart' show signingKeyServiceProvider;
import '../profile/profile_done_controller.dart';
import '../profile/profile_providers.dart';
import '../push/push_providers.dart';
import 'settings_controller.dart';
import 'sign_out_service.dart';

final signOutServiceProvider = Provider<SignOutService>((ref) {
  // نلتقط حساب القاعدة الآن: بعد الخروج يتبدل databaseProvider إلى قاعدة الذاكرة قبل أن يجري المسح.
  final target = ref.watch(dbTargetProvider);
  return SignOutService(
    unregisterDevice: () async => ref.read(deviceRegistrationProvider)?.unregister(),
    signOut: () => ref.read(authGatewayProvider).signOut(),
    wipeLocalData: LocalDataWiper(
      clearDatabase: () async {
        switch (target.kind) {
          case DbTargetKind.account:
            // إغلاق القاعدة يجري عند تبدّل الحساب؛ حذف الملف يزيل البيانات كلها.
            final dir = await getApplicationDocumentsDirectory();
            deleteDatabaseFiles(dir.path, target.fileName!);
          case DbTargetKind.local:
            await clearAllTables(ref.read(databaseProvider));
          case DbTargetKind.none:
            break;
        }
      },
      clearKeys: () async {
        await ref.read(identityKeyServiceProvider).clear();
        await ref.read(signingKeyServiceProvider).clear();
      },
      clearFiles: IoLocalFiles.deleteAll,
      clearPrefs: () => ref.read(profileDoneProvider.notifier).clear(),
    ).wipe,
  );
});

/// بطاقة ملفي أعلى الإعدادات: الاسم والنبذة (أو الهاتف)، والضغط يفتح التعديل.
class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    ref.watch(myProfileWarmupProvider); // يجلب ملفي مرة إن لم يُخزَّن بعد
    final user = ref.watch(myProfileProvider).valueOrNull;
    final name = (user?.displayName.trim().isNotEmpty ?? false) ? user!.displayName.trim() : (user?.phone ?? l.profile);
    final subtitle = (user?.about.trim().isNotEmpty ?? false) ? user!.about.trim() : user?.phone;

    return AppCard(
      onTap: () => context.push(Routes.editProfile),
      child: Row(
        children: [
          CircleAvatar(radius: 28, child: Text(name.characters.first)),
          const SizedBox(width: Gaps.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (subtitle != null) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          Icon(Icons.edit_outlined, semanticLabel: l.editProfile),
        ],
      ),
    );
  }
}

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
          const _ProfileHeader(),
          const SizedBox(height: 24),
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

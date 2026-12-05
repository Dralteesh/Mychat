import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/permissions/permission_rationale.dart';
import '../../core/providers.dart' show sharedPrefsProvider;
import '../../domain/entities/connection_status.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/mesh/mesh_runtime.dart';
import '../mesh/mesh_providers.dart';
import 'connection_status_provider.dart';

/// حالة الاتصال: الإنترنت، الأقران القريبون، وتشغيل الاتصال القريب (مع إعادة المحاولة).
class ConnectionScreen extends ConsumerWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final status = ref.watch(connectionStatusProvider);
    final peers = ref.watch(nearbyPeersProvider);
    final runtime = ref.watch(meshRuntimeProvider);
    final mesh = ref.watch(meshRuntimeStateProvider);

    final (icon, label) = switch (status) {
      ConnectionStatus.online => (Icons.cloud_done_outlined, l.connOnline),
      ConnectionStatus.nearby => (Icons.wifi_tethering, l.connNearby),
      ConnectionStatus.offline => (Icons.cloud_off_outlined, l.connOffline),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l.connection)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(leading: Icon(icon, size: 32), title: Text(label), subtitle: Text(l.nearbyPeersCount(peers))),
          const Divider(),
          if (runtime == null)
            ListTile(leading: const Icon(Icons.info_outline), title: Text(l.meshUnsupported))
          else ...[
            ListTile(leading: Icon(_meshIcon(mesh)), title: Text(_meshLabel(l, mesh))),
            if (mesh == MeshRuntimeState.permissionDenied || mesh == MeshRuntimeState.failed || mesh == MeshRuntimeState.stopped)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () async {
                        final ok = await confirmRationale(context, RationaleKind.nearby, PrefsRationaleSeenStore(ref.read(sharedPrefsProvider)));
                        if (ok) await runtime.start();
                      },
                      child: Text(l.retry),
                    ),
                    if (mesh == MeshRuntimeState.permissionDenied)
                      OutlinedButton(
                        onPressed: () async {
                          if (await confirmOpenSettings(context, RationaleKind.nearby)) await openAppSettings();
                        },
                        child: Text(l.openSettings),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  static IconData _meshIcon(MeshRuntimeState s) => switch (s) {
        MeshRuntimeState.running => Icons.check_circle_outline,
        MeshRuntimeState.starting => Icons.hourglass_top,
        MeshRuntimeState.stopped => Icons.pause_circle_outline,
        MeshRuntimeState.permissionDenied => Icons.lock_outline,
        MeshRuntimeState.failed => Icons.error_outline,
      };

  static String _meshLabel(AppLocalizations l, MeshRuntimeState s) => switch (s) {
        MeshRuntimeState.running => l.meshRunning,
        MeshRuntimeState.starting => l.meshStarting,
        MeshRuntimeState.stopped => l.meshStopped,
        MeshRuntimeState.permissionDenied => l.meshPermissionDenied,
        MeshRuntimeState.failed => l.meshFailed,
      };
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../domain/entities/connection_status.dart';
import '../../l10n/gen/app_localizations.dart';
import 'connection_status_provider.dart';

/// شريط أعلى قائمة المحادثات يظهر فقط عند غياب الإنترنت. الضغط يفتح شاشة حالة الاتصال.
class ConnectionBanner extends ConsumerWidget {
  const ConnectionBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectionStatusProvider);
    if (status == ConnectionStatus.online) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final nearby = status == ConnectionStatus.nearby;
    return Material(
      color: nearby ? scheme.tertiaryContainer : scheme.errorContainer,
      child: InkWell(
        onTap: () => context.push(Routes.connection),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(nearby ? Icons.wifi_tethering : Icons.cloud_off_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(nearby ? l.connNearby : l.connOffline)),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/gen/app_localizations.dart';
import 'onboarding_controller.dart';

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.forum_rounded, size: 88, color: scheme.primary),
              const SizedBox(height: 32),
              Text(l.onboardingTitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              Text(l.onboardingBody, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
              const Spacer(),
              FilledButton(
                onPressed: () => ref.read(onboardingDoneProvider.notifier).complete(),
                child: Text(l.getStarted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

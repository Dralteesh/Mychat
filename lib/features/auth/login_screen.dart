import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/gen/app_localizations.dart';
import 'auth_error_text.dart';
import 'login_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(loginControllerProvider);
    final ctrl = ref.read(loginControllerProvider.notifier);
    final inCodeStep = state.step == LoginStep.code;

    return Scaffold(
      appBar: AppBar(title: Text(l.login)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (!inCodeStep) ...[
              TextField(
                controller: _phone,
                enabled: !state.busy,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: InputDecoration(labelText: l.phoneLabel, helperText: l.phoneHelper),
                onSubmitted: (v) => ctrl.submitPhone(v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: state.busy ? null : () => ctrl.submitPhone(_phone.text),
                child: _label(state.busy, l.sendCode),
              ),
            ] else ...[
              Text(l.codeSentTo(state.phone ?? ''), textDirection: TextDirection.ltr),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                enabled: !state.busy,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                maxLength: 6,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: InputDecoration(labelText: l.codeLabel, counterText: ''),
                onSubmitted: (v) => ctrl.submitCode(v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: state.busy ? null : () => ctrl.submitCode(_code.text),
                child: _label(state.busy, l.verify),
              ),
              const SizedBox(height: 8),
              _ResendButton(
                availableAt: state.resendAvailableAt,
                enabled: !state.busy,
                onResend: ctrl.resend,
              ),
              TextButton(
                onPressed: state.busy
                    ? null
                    : () {
                        _code.clear();
                        ctrl.editPhone();
                      },
                child: Text(l.changeNumber),
              ),
            ],
            if (state.error != null) ...[
              const SizedBox(height: 12),
              Text(
                authErrorText(l, state.error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _label(bool busy, String text) => busy
      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
      : Text(text);
}

/// زر إعادة الإرسال مع عدّ تنازلي بالثواني.
class _ResendButton extends StatelessWidget {
  const _ResendButton({required this.availableAt, required this.enabled, required this.onResend});

  final DateTime? availableAt;
  final bool enabled;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<int>(
      stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
      builder: (context, _) {
        final ms = availableAt?.difference(DateTime.now()).inMilliseconds ?? 0;
        final left = ms <= 0 ? 0 : (ms / 1000).ceil();
        if (left > 0) {
          return TextButton(onPressed: null, child: Text(l.resendIn(left)));
        }
        return TextButton(onPressed: enabled ? onResend : null, child: Text(l.resendCode));
      },
    );
  }
}

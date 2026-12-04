import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../domain/repositories/auth_gateway.dart';
import '../../domain/validators/input_validators.dart';

enum LoginStep { phone, code }

class LoginState extends Equatable {
  const LoginState({
    this.step = LoginStep.phone,
    this.busy = false,
    this.phone,
    this.verificationId,
    this.error,
    this.resendAvailableAt,
  });

  final LoginStep step;
  final bool busy;

  /// الرقم المُطبَّع (E.164) بعد قبوله.
  final String? phone;
  final String? verificationId;
  final AuthFailureCode? error;
  final DateTime? resendAvailableAt;

  LoginState copyWith({
    LoginStep? step,
    bool? busy,
    String? phone,
    String? verificationId,
    AuthFailureCode? error,
    bool clearError = false,
    DateTime? resendAvailableAt,
  }) =>
      LoginState(
        step: step ?? this.step,
        busy: busy ?? this.busy,
        phone: phone ?? this.phone,
        verificationId: verificationId ?? this.verificationId,
        error: clearError ? null : (error ?? this.error),
        resendAvailableAt: resendAvailableAt ?? this.resendAvailableAt,
      );

  @override
  List<Object?> get props => [step, busy, phone, verificationId, error, resendAvailableAt];
}

class LoginController extends StateNotifier<LoginState> {
  LoginController(
    this._auth, {
    DateTime Function()? now,
    this.resendCooldown = const Duration(seconds: 60),
  })  : _now = now ?? DateTime.now,
        super(const LoginState());

  final AuthGateway _auth;
  final DateTime Function() _now;
  final Duration resendCooldown;

  bool get canResend {
    final at = state.resendAvailableAt;
    return state.step == LoginStep.code && !state.busy && at != null && !_now().isBefore(at);
  }

  Future<void> submitPhone(String raw) async {
    if (state.busy) return;
    final phone = InputValidators.normalizePhone(raw);
    if (phone == null) {
      state = state.copyWith(error: AuthFailureCode.invalidPhone);
      return;
    }
    await _send(phone);
  }

  Future<void> resend() async {
    final phone = state.phone;
    if (phone == null || !canResend) return;
    await _send(phone);
  }

  Future<void> _send(String phone) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final result = await _auth.sendCode(phone);
      if (!mounted) return;
      switch (result) {
        case CodeSent(:final verificationId):
          state = state.copyWith(
            busy: false,
            step: LoginStep.code,
            phone: phone,
            verificationId: verificationId,
            resendAvailableAt: _now().add(resendCooldown),
          );
        case AutoVerified():
          // تغيّرت حالة الجلسة؛ الموجِّه ينقل المستخدم تلقائيًا.
          state = state.copyWith(busy: false, phone: phone);
      }
    } on AuthFailure catch (e) {
      if (mounted) state = state.copyWith(busy: false, error: e.code);
    } catch (_) {
      if (mounted) state = state.copyWith(busy: false, error: AuthFailureCode.unknown);
    }
  }

  Future<void> submitCode(String raw) async {
    final id = state.verificationId;
    if (state.busy || id == null) return;
    final code = InputValidators.normalizeOtp(raw);
    if (code == null) {
      state = state.copyWith(error: AuthFailureCode.invalidCode);
      return;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      await _auth.confirmCode(verificationId: id, code: code);
      if (mounted) state = state.copyWith(busy: false);
    } on AuthFailure catch (e) {
      if (mounted) state = state.copyWith(busy: false, error: e.code);
    } catch (_) {
      if (mounted) state = state.copyWith(busy: false, error: AuthFailureCode.unknown);
    }
  }

  /// يعود إلى خطوة إدخال الرقم.
  void editPhone() => state = LoginState(phone: state.phone);
}

final loginControllerProvider = StateNotifierProvider.autoDispose<LoginController, LoginState>(
  (ref) => LoginController(ref.watch(authGatewayProvider)),
);

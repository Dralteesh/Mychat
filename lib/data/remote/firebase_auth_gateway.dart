import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/repositories/auth_gateway.dart';

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuthGateway([FirebaseAuth? auth]) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  int? _resendToken;

  @override
  Stream<String?> uidChanges() => _auth.authStateChanges().map((u) => u?.uid);

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  String? get currentPhone => _auth.currentUser?.phoneNumber;

  @override
  Future<PhoneCodeResult> sendCode(String phoneE164) {
    final done = Completer<PhoneCodeResult>();
    _auth.verifyPhoneNumber(
      phoneNumber: phoneE164,
      forceResendingToken: _resendToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (cred) async {
        try {
          await _auth.signInWithCredential(cred);
          if (!done.isCompleted) done.complete(const AutoVerified());
        } on FirebaseAuthException catch (e) {
          // بعد codeSent يُتجاهل الفشل: يبقى الإدخال اليدوي متاحًا.
          if (!done.isCompleted) done.completeError(AuthFailure(_map(e.code)));
        }
      },
      verificationFailed: (e) {
        if (!done.isCompleted) done.completeError(AuthFailure(_map(e.code)));
      },
      codeSent: (id, token) {
        _resendToken = token;
        if (!done.isCompleted) done.complete(CodeSent(id));
      },
      codeAutoRetrievalTimeout: (_) {},
    );
    return done.future;
  }

  @override
  Future<void> confirmCode({required String verificationId, required String code}) async {
    try {
      final cred = PhoneAuthProvider.credential(verificationId: verificationId, smsCode: code);
      await _auth.signInWithCredential(cred);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_map(e.code));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  static AuthFailureCode _map(String code) {
    switch (code) {
      case 'invalid-phone-number':
        return AuthFailureCode.invalidPhone;
      case 'invalid-verification-code':
        return AuthFailureCode.invalidCode;
      case 'session-expired':
      case 'code-expired':
        return AuthFailureCode.codeExpired;
      case 'too-many-requests':
      case 'quota-exceeded':
        return AuthFailureCode.tooManyRequests;
      case 'network-request-failed':
        return AuthFailureCode.network;
      default:
        return AuthFailureCode.unknown;
    }
  }
}

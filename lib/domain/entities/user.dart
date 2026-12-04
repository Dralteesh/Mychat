import 'package:equatable/equatable.dart';

class AppUser extends Equatable {
  const AppUser({
    required this.uid,
    required this.displayName,
    required this.phone,
    required this.publicKey,
    this.photoUrl,
    this.about = '',
    this.lastSeen,
  });

  final String uid;
  final String displayName;
  final String phone;

  /// المفتاح العام (base64) للتشفير من طرف إلى طرف. المفتاح الخاص لا يغادر الجهاز.
  final String publicKey;
  final String? photoUrl;
  final String about;
  final DateTime? lastSeen;

  AppUser copyWith({
    String? displayName,
    String? photoUrl,
    String? about,
    String? publicKey,
    DateTime? lastSeen,
  }) =>
      AppUser(
        uid: uid,
        phone: phone,
        displayName: displayName ?? this.displayName,
        publicKey: publicKey ?? this.publicKey,
        photoUrl: photoUrl ?? this.photoUrl,
        about: about ?? this.about,
        lastSeen: lastSeen ?? this.lastSeen,
      );

  @override
  List<Object?> get props => [uid, displayName, phone, publicKey, photoUrl, about, lastSeen];
}

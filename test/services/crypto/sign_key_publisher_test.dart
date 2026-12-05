import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/profile_repository.dart';
import 'package:mychat/services/crypto/sign_key_publisher.dart';
import 'package:mychat/services/crypto/signing_key_service.dart';

import 'fake_signature_algorithm.dart';

class _Repo implements ProfileRepository {
  AppUser? profile;
  bool offline = false;
  final updates = <String>[];

  @override
  Future<AppUser?> fetch(String uid) async {
    if (offline) throw Exception('offline');
    return profile;
  }

  @override
  Future<void> save(AppUser user, {required bool isNew}) async => profile = user;

  @override
  Future<void> updateSignPublicKey(String uid, String signPublicKey) async {
    if (offline) throw Exception('offline');
    updates.add(signPublicKey);
    profile = profile?.copyWith(signPublicKey: signPublicKey);
  }
}

void main() {
  late _Repo repo;
  late SigningKeyService keys;
  late SignKeyPublisher publisher;

  setUp(() {
    repo = _Repo()..profile = const AppUser(uid: 'u1', displayName: 'علي', phone: '+966501234567', publicKey: 'pk');
    keys = SigningKeyService(FakeSignatureAlgorithm(), MemKeyStore());
    publisher = SignKeyPublisher(uid: 'u1', keys: keys, profiles: repo);
  });

  test('ينشر المفتاح عند غيابه', () async {
    expect(await publisher.publishIfNeeded(), isTrue);
    expect(repo.updates, [await keys.ensurePublicKey()]);
    expect(repo.profile!.displayName, 'علي');
  });

  test('لا ينشر مرة ثانية إن كان مطابقًا', () async {
    await publisher.publishIfNeeded();
    expect(await publisher.publishIfNeeded(), isTrue);
    expect(repo.updates.length, 1);
  });

  test('يستبدل المنشور إن تغيّر المحلي (إعادة تثبيت)', () async {
    repo.profile = repo.profile!.copyWith(signPublicKey: 'OLD');
    await publisher.publishIfNeeded();
    expect(repo.updates.single, isNot('OLD'));
  });

  test('بلا ملف شخصي: false وبلا كتابة', () async {
    repo.profile = null;
    expect(await publisher.publishIfNeeded(), isFalse);
    expect(repo.updates, isEmpty);
  });

  test('فشل الشبكة: false ولا يرمي، ونجاح عند إعادة المحاولة', () async {
    repo.offline = true;
    expect(await publisher.publishIfNeeded(), isFalse);
    repo.offline = false;
    expect(await publisher.publishIfNeeded(), isTrue);
    expect(repo.updates.length, 1);
  });
}

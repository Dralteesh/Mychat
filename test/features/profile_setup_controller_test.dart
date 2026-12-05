import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/auth_gateway.dart';
import 'package:mychat/domain/repositories/profile_repository.dart';
import 'package:mychat/features/profile/profile_setup_controller.dart';
import 'package:mychat/services/crypto/identity_key_service.dart';
import 'package:mychat/services/crypto/key_pair_generator.dart';
import 'package:mychat/services/crypto/key_value_store.dart';

class _Auth implements AuthGateway {
  _Auth({this.uid = 'u1', this.phone = '+966501234567'});
  final String? uid;
  final String? phone;

  @override
  String? get currentUid => uid;
  @override
  String? get currentPhone => phone;
  @override
  Stream<String?> uidChanges() => const Stream.empty();
  @override
  Future<PhoneCodeResult> sendCode(String p) => throw UnimplementedError();
  @override
  Future<void> confirmCode({required String verificationId, required String code}) => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
}

class _Repo implements ProfileRepository {
  AppUser? existing;
  bool failSave = false;
  AppUser? saved;
  bool? savedIsNew;

  @override
  Future<AppUser?> fetch(String uid) async => existing;

  @override
  Future<void> save(AppUser user, {required bool isNew}) async {
    if (failSave) throw Exception('offline');
    saved = user;
    savedIsNew = isNew;
  }

  @override
  Future<void> updateSignPublicKey(String uid, String signPublicKey) async {}
}

class _Store implements KeyValueStore {
  final m = <String, String>{};
  @override
  Future<String?> read(String k) async => m[k];
  @override
  Future<void> write(String k, String v) async => m[k] = v;
  @override
  Future<void> delete(String k) async => m.remove(k);
}

class _Gen implements KeyPairGenerator {
  @override
  Future<RawKeyPair> generate() async =>
      RawKeyPair(publicKey: Uint8List.fromList(List.filled(32, 7)), secretKey: Uint8List.fromList(List.filled(32, 9)));
}

void main() {
  late _Repo repo;
  late List<String> done;

  ProfileSetupController make({AuthGateway? auth}) => ProfileSetupController(
        auth: auth ?? _Auth(),
        profiles: repo,
        keys: IdentityKeyService(_Gen(), _Store()),
        markDone: (uid) async => done.add(uid),
      );

  setUp(() {
    repo = _Repo();
    done = [];
  });

  test('اسم غير صالح: خطأ بلا حفظ', () async {
    final c = make();
    expect(await c.submit(name: 'أ'), isFalse);
    expect(c.state.error, ProfileError.invalidName);
    expect(repo.saved, isNull);
    expect(done, isEmpty);
  });

  test('غير مسجّل: notSignedIn', () async {
    final c = make(auth: _Auth(uid: null, phone: null));
    expect(await c.submit(name: 'أحمد'), isFalse);
    expect(c.state.error, ProfileError.notSignedIn);
  });

  test('نجاح أول مرة: يحفظ المفتاح العام وisNew وعلامة الاكتمال', () async {
    final c = make();
    expect(await c.submit(name: '  أحمد   علي ', about: ' مرحبًا '), isTrue);
    expect(repo.saved!.displayName, 'أحمد علي');
    expect(repo.saved!.about, 'مرحبًا');
    expect(repo.saved!.phone, '+966501234567');
    expect(repo.saved!.publicKey, isNotEmpty);
    expect(repo.savedIsNew, isTrue);
    expect(done, ['u1']);
    expect(c.state.error, isNull);
  });

  test('ملف موجود: isNew=false ويحافظ على الصورة', () async {
    repo.existing = const AppUser(
      uid: 'u1',
      displayName: 'قديم',
      phone: '+966501234567',
      publicKey: 'old',
      photoUrl: 'https://x/p.jpg',
    );
    final c = make();
    expect(await c.submit(name: 'جديد'), isTrue);
    expect(repo.savedIsNew, isFalse);
    expect(repo.saved!.photoUrl, 'https://x/p.jpg');
  });

  test('فشل الحفظ: خطأ failed ولا تُسجَّل علامة الاكتمال', () async {
    repo.failSave = true;
    final c = make();
    expect(await c.submit(name: 'أحمد'), isFalse);
    expect(c.state.error, ProfileError.failed);
    expect(c.state.busy, isFalse);
    expect(done, isEmpty);
  });

  test('loadExisting يعيد الملف الموجود', () async {
    repo.existing = const AppUser(uid: 'u1', displayName: 'س', phone: '+1', publicKey: 'k');
    expect((await make().loadExisting())?.displayName, 'س');
  });
}

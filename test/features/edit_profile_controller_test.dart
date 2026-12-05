import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/auth_gateway.dart';
import 'package:mychat/domain/repositories/profile_repository.dart';
import 'package:mychat/features/profile/edit_profile_controller.dart';

const _me = AppUser(
  uid: 'u1',
  displayName: 'أحمد',
  phone: '+966501234567',
  publicKey: 'pk',
  signPublicKey: 'sk',
  photoUrl: 'https://x/p.jpg',
  about: 'مرحبًا',
);

class _Auth implements AuthGateway {
  _Auth({this.uid = 'u1'});
  final String? uid;

  @override
  String? get currentUid => uid;
  @override
  String? get currentPhone => '+966501234567';
  @override
  Stream<String?> uidChanges() => const Stream.empty();
  @override
  Future<PhoneCodeResult> sendCode(String p) => throw UnimplementedError();
  @override
  Future<void> confirmCode({required String verificationId, required String code}) => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
}

class _Profiles implements ProfileRepository {
  AppUser? remote = _me;
  bool offline = false;
  int fetches = 0;

  @override
  Future<AppUser?> fetch(String uid) async {
    fetches++;
    if (offline) throw Exception('offline');
    return remote;
  }

  @override
  Future<void> save(AppUser user, {required bool isNew}) => throw UnimplementedError();
  @override
  Future<void> updateSignPublicKey(String uid, String signPublicKey) => throw UnimplementedError();
}

class _Editor implements ProfileEditGateway {
  final calls = <({String uid, String name, String about})>[];
  Object? error;

  @override
  Future<void> updateFields(String uid, {required String displayName, required String about}) async {
    if (error != null) throw error!;
    calls.add((uid: uid, name: displayName, about: about));
  }
}

void main() {
  late _Profiles profiles;
  late _Editor editor;
  late Map<String, AppUser> local;
  late bool localWriteFails;

  EditProfileController make({String? uid = 'u1'}) => EditProfileController(
        auth: _Auth(uid: uid),
        profiles: profiles,
        editor: editor,
        readLocal: (id) async => local[id],
        writeLocal: (u) async {
          if (localWriteFails) throw Exception('disk');
          local[u.uid] = u;
        },
      );

  setUp(() {
    profiles = _Profiles();
    editor = _Editor();
    local = {};
    localWriteFails = false;
  });

  group('load', () {
    test('السحابة أولًا وتُخزَّن محليًا', () async {
      final u = await make().load();
      expect(u, _me);
      expect(local['u1'], _me);
    });

    test('فشل السحابة: النسخة المحلية', () async {
      local['u1'] = _me.copyWith(displayName: 'محلي');
      profiles.offline = true;
      final u = await make().load();
      expect(u!.displayName, 'محلي');
    });

    test('لا سحابة ولا محلي: null', () async {
      profiles.offline = true;
      expect(await make().load(), isNull);
    });

    test('غير مسجّل: null دون طلبات', () async {
      expect(await make(uid: null).load(), isNull);
      expect(profiles.fetches, 0);
    });

    test('فشل التخزين المحلي لا يمنع العرض', () async {
      localWriteFails = true;
      expect(await make().load(), _me);
    });
  });

  group('save', () {
    test('اسم غير صالح: خطأ بلا حفظ', () async {
      final c = make();
      await c.load();
      expect(await c.save(name: ' أ '), isFalse);
      expect(c.state.error, EditProfileError.invalidName);
      expect(editor.calls, isEmpty);
    });

    test('غير مسجّل', () async {
      final c = make(uid: null);
      expect(await c.save(name: 'أحمد'), isFalse);
      expect(c.state.error, EditProfileError.notSignedIn);
    });

    test('نجاح: قيم مُطبَّعة في السحابة، ومحليًا مع بقاء المفاتيح والهاتف والصورة', () async {
      final c = make();
      await c.load();
      expect(await c.save(name: '  أحمد   علي ', about: '  نبذة جديدة '), isTrue);

      expect(editor.calls.single.name, 'أحمد علي');
      expect(editor.calls.single.about, 'نبذة جديدة');
      final cached = local['u1']!;
      expect(cached.displayName, 'أحمد علي');
      expect(cached.about, 'نبذة جديدة');
      expect(cached.publicKey, 'pk');
      expect(cached.signPublicKey, 'sk');
      expect(cached.phone, '+966501234567');
      expect(cached.photoUrl, 'https://x/p.jpg');
      expect(c.state.error, isNull);
      expect(c.state.busy, isFalse);
    });

    test('النبذة الطويلة تُقتطع عند الحد', () async {
      final c = make();
      await c.load();
      await c.save(name: 'أحمد', about: 'x' * 300);
      expect(editor.calls.single.about.length, 140);
    });

    test('لا تغيير: ينجح دون كتابة', () async {
      final c = make();
      await c.load();
      expect(await c.save(name: ' أحمد ', about: 'مرحبًا'), isTrue);
      expect(editor.calls, isEmpty);
    });

    test('بلا load سابق: يجلب ملفي من السحابة ثم يحفظ', () async {
      final c = make();
      expect(await c.save(name: 'جديد'), isTrue);
      expect(editor.calls.single.name, 'جديد');
      expect(local['u1']!.publicKey, 'pk');
    });

    test('لا ملف في السحابة: فشل بلا كتابة', () async {
      profiles.remote = null;
      final c = make();
      expect(await c.save(name: 'جديد'), isFalse);
      expect(c.state.error, EditProfileError.failed);
      expect(editor.calls, isEmpty);
    });

    test('فشل الكتابة في السحابة: failed ولا يتغير المحلي', () async {
      final c = make();
      await c.load();
      editor.error = Exception('offline');
      expect(await c.save(name: 'جديد'), isFalse);
      expect(c.state.error, EditProfileError.failed);
      expect(local['u1']!.displayName, 'أحمد');
    });

    test('فشل التخزين المحلي بعد نجاح السحابة يبقى نجاحًا', () async {
      final c = make();
      await c.load();
      localWriteFails = true;
      expect(await c.save(name: 'جديد'), isTrue);
      expect(editor.calls.single.name, 'جديد');
    });

    test('النجاح يمسح الخطأ السابق، وتعديل ثانٍ يبني على الأول', () async {
      final c = make();
      await c.load();
      await c.save(name: 'أ');
      expect(c.state.error, isNotNull);
      await c.save(name: 'اسم أول', about: 'ن');
      expect(c.state.error, isNull);
      await c.save(name: 'اسم أول', about: 'نبذة ثانية');
      expect(editor.calls.last.about, 'نبذة ثانية');
      expect(local['u1']!.displayName, 'اسم أول');
    });
  });
}

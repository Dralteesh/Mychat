import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/repositories/mute_gateway.dart';
import 'package:mychat/services/push/mute_service.dart';

import '../../helpers/fakes.dart';

class _Gateway implements MuteGateway {
  final remote = StreamController<Set<String>>.broadcast();
  final writes = <(String, String, bool)>[];
  Object? error;

  @override
  Stream<Set<String>> watchMuted(String uid) => remote.stream;

  @override
  Future<void> setMuted(String uid, String conversationId, bool muted) async {
    if (error != null) throw error!;
    writes.add((uid, conversationId, muted));
  }
}

/// مخزن بقائمة محادثات قابلة للبث.
class _Store extends FakeChatLocalStore {
  final convStream = StreamController<List<Conversation>>.broadcast();

  @override
  Stream<List<Conversation>> watchConversations() => convStream.stream;

  void emit(List<String> ids) => convStream.add([
        for (final id in ids) Conversation(id: id, kind: ConversationKind.direct, memberIds: const ['a', 'b'], isMuted: mutedIds.contains(id)),
      ]);
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  group('computeMuteChanges', () {
    test('لا فرق: لا تغييرات', () {
      expect(computeMuteChanges(local: {'a': true, 'b': false}, remote: {'a'}), isEmpty);
    });

    test('يطبّق الكتم وإلغاءه بحسب السحابة', () {
      final r = computeMuteChanges(local: {'a': false, 'b': true, 'c': false}, remote: {'a'});
      expect(r, {'a': true, 'b': false});
    });

    test('بعيد مكتوم لم يُنشأ محليًا يُتجاهل', () {
      expect(computeMuteChanges(local: {'a': false}, remote: {'zzz'}), isEmpty);
    });
  });

  group('MuteService', () {
    late _Gateway gw;
    late _Store store;
    late MuteService service;

    setUp(() {
      gw = _Gateway();
      store = _Store();
      service = MuteService(uid: 'me', gateway: gw, store: store)..start();
    });

    tearDown(() async {
      await service.dispose();
      await gw.remote.close();
      await store.convStream.close();
    });

    test('setMuted يكتب للسحابة فقط (لا يلمس المحلي مباشرة)', () async {
      expect(await service.setMuted('a_b', true), isTrue);
      expect(gw.writes, [('me', 'a_b', true)]);
      expect(store.mutedIds, isEmpty);
    });

    test('فشل الكتابة يعيد false ولا يرمي', () async {
      gw.error = Exception('permission-denied');
      expect(await service.setMuted('a_b', true), isFalse);
    });

    test('اللقطة البعيدة تُطبَّق على المحادثات المحلية', () async {
      store.emit(['a_b', 'c_d']);
      gw.remote.add({'a_b'});
      await settle();
      expect(store.mutedIds, {'a_b'});
    });

    test('إلغاء الكتم البعيد يُطبَّق محليًا', () async {
      store.mutedIds.add('a_b');
      store.emit(['a_b']);
      gw.remote.add({'a_b'});
      await settle();
      expect(store.mutedIds, {'a_b'});

      gw.remote.add(<String>{});
      await settle();
      expect(store.mutedIds, isEmpty);
    });

    test('قبل أول لقطة بعيدة لا يُمسح الكتم المحلي', () async {
      store.mutedIds.add('a_b');
      store.emit(['a_b']);
      await settle();
      expect(store.mutedIds, {'a_b'});
    });

    test('محادثة تظهر محليًا بعد وصول الكتم تُكتم عند ظهورها', () async {
      gw.remote.add({'late'});
      await settle();
      expect(store.mutedIds, isEmpty);

      store.emit(['late']);
      await settle();
      expect(store.mutedIds, {'late'});
    });

    test('بعد dispose لا يُطبَّق شيء', () async {
      store.emit(['a_b']);
      await service.dispose();
      gw.remote.add({'a_b'});
      await settle();
      expect(store.mutedIds, isEmpty);
    });
  });
}

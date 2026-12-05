import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/permissions/permission_rationale.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemSeen implements RationaleSeenStore {
  final seen = <RationaleKind>{};
  @override
  bool isSeen(RationaleKind kind) => seen.contains(kind);
  @override
  Future<void> markSeen(RationaleKind kind) async => seen.add(kind);
}

void main() {
  group('rationaleFor', () {
    test('كل نوع له نص عربي وإنجليزي غير فارغ ومختلف', () {
      for (final k in RationaleKind.values) {
        final ar = rationaleFor(k, 'ar');
        final en = rationaleFor(k, 'en');
        expect(ar.title, isNotEmpty);
        expect(ar.body, isNotEmpty);
        expect(en.title, isNotEmpty);
        expect(en.body, isNotEmpty);
        expect(ar.title, isNot(en.title));
      }
    });
  });

  group('PrefsRationaleSeenStore', () {
    test('يحفظ لكل نوع على حدة', () async {
      SharedPreferences.setMockInitialValues({});
      final store = PrefsRationaleSeenStore(await SharedPreferences.getInstance());
      expect(store.isSeen(RationaleKind.camera), isFalse);
      await store.markSeen(RationaleKind.camera);
      expect(store.isSeen(RationaleKind.camera), isTrue);
      expect(store.isSeen(RationaleKind.microphone), isFalse);
    });
  });

  group('confirmRationale', () {
    late MemSeen store;
    bool? result;

    setUp(() {
      store = MemSeen();
      result = null;
    });

    Widget host(RationaleKind kind) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () async => result = await confirmRationale(ctx, kind, store),
                child: const Text('اطلب'),
              ),
            ),
          ),
        );

    testWidgets('أول مرة: يعرض الشرح، والمتابعة تعيد true وتسجّل المشاهدة', (tester) async {
      await tester.pumpWidget(host(RationaleKind.microphone));
      await tester.tap(find.text('اطلب'));
      await tester.pumpAndSettle();
      expect(find.text('Microphone access'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(store.isSeen(RationaleKind.microphone), isTrue);
    });

    testWidgets('«ليس الآن» تعيد false ولا تسجّل المشاهدة (يُعرض الشرح ثانية)', (tester) async {
      await tester.pumpWidget(host(RationaleKind.camera));
      await tester.tap(find.text('اطلب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(store.isSeen(RationaleKind.camera), isFalse);
    });

    testWidgets('بعد المشاهدة لا يظهر حوار ويعيد true مباشرة', (tester) async {
      store.seen.add(RationaleKind.location);
      await tester.pumpWidget(host(RationaleKind.location));
      await tester.tap(find.text('اطلب'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(result, isTrue);
    });

    testWidgets('الإغلاق بالضغط خارج الحوار = false', (tester) async {
      await tester.pumpWidget(host(RationaleKind.nearby));
      await tester.tap(find.text('اطلب'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });
  });

  group('confirmOpenSettings', () {
    testWidgets('فتح الإعدادات = true، ليس الآن = false', (tester) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async => result = await confirmOpenSettings(ctx, RationaleKind.camera),
              child: const Text('x'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('x'));
      await tester.pumpAndSettle();
      expect(find.text('Permission denied'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(result, isTrue);

      await tester.tap(find.text('x'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });
  });
}

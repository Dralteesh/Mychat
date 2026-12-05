import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/permissions/permission_rationale.dart';

class _Seen implements RationaleSeenStore {
  final seen = <RationaleKind>{};
  @override
  bool isSeen(RationaleKind kind) => seen.contains(kind);
  @override
  Future<void> markSeen(RationaleKind kind) async => seen.add(kind);
}

void main() {
  late _Seen store;
  bool? result;

  Widget host({required bool video}) => MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async => result = await confirmCallRationales(ctx, store, video: video),
              child: const Text('call'),
            ),
          ),
        ),
      );

  setUp(() {
    store = _Seen();
    result = null;
  });

  testWidgets('مكالمة صوتية: شرح الميكروفون فقط', (tester) async {
    await tester.pumpWidget(host(video: false));
    await tester.tap(find.text('call'));
    await tester.pumpAndSettle();
    expect(find.text('Microphone access'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(store.isSeen(RationaleKind.camera), isFalse);
  });

  testWidgets('مكالمة فيديو: الميكروفون ثم الكاميرا', (tester) async {
    await tester.pumpWidget(host(video: true));
    await tester.tap(find.text('call'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Camera access'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('«ليس الآن» على الميكروفون يلغي المكالمة', (tester) async {
    await tester.pumpWidget(host(video: true));
    await tester.tap(find.text('call'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    expect(find.text('Camera access'), findsNothing);
  });

  testWidgets('بعد مشاهدة الشرحين لا يظهر شيء', (tester) async {
    store.seen.addAll([RationaleKind.microphone, RationaleKind.camera]);
    await tester.pumpWidget(host(video: true));
    await tester.tap(find.text('call'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });
}

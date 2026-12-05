import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/call.dart';
import 'package:mychat/features/calls/call_view.dart';
import 'package:mychat/l10n/gen/app_localizations.dart';
import 'package:mychat/services/calls/call_controller.dart';
import 'package:mychat/services/calls/call_state_machine.dart';

CallSnapshot _connected(CallType type) => CallSnapshot(
      phase: CallPhase.connected,
      session: CallSession(
        id: 'c1',
        callerId: 'a',
        calleeId: 'b',
        type: type,
        state: CallState.accepted,
        createdAt: DateTime(2026, 1, 1),
      ),
    );

Widget _app(CallView view) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: view,
    );

void main() {
  testWidgets('مكالمة فيديو متصلة: تظهر طبقة الفيديو وأزرار الكاميرا', (tester) async {
    var toggled = 0;
    var switched = 0;
    await tester.pumpWidget(_app(CallView(
      snapshot: _connected(CallType.video),
      peerName: 'سارة',
      onHangup: () {},
      onToggleMute: () {},
      video: const SizedBox(key: Key('video')),
      onToggleCamera: () => toggled++,
      onSwitchCamera: () => switched++,
    )));

    expect(find.byKey(const Key('video')), findsOneWidget);
    await tester.tap(find.byTooltip('Turn camera off'));
    await tester.tap(find.byTooltip('Switch camera'));
    expect(toggled, 1);
    expect(switched, 1);
  });

  testWidgets('كاميرا مطفأة: زر التشغيل ويعطّل التبديل', (tester) async {
    await tester.pumpWidget(_app(CallView(
      snapshot: _connected(CallType.video),
      peerName: 'سارة',
      onHangup: () {},
      onToggleMute: () {},
      video: const SizedBox(),
      cameraOn: false,
      onToggleCamera: () {},
      onSwitchCamera: () {},
    )));

    expect(find.byTooltip('Turn camera on'), findsOneWidget);
    final switchButton = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.cameraswitch));
    expect(switchButton.onPressed, isNull);
  });

  testWidgets('مكالمة صوتية: لا طبقة فيديو ولا أزرار كاميرا', (tester) async {
    await tester.pumpWidget(_app(CallView(
      snapshot: _connected(CallType.audio),
      peerName: 'سارة',
      onHangup: () {},
      onToggleMute: () {},
      video: const SizedBox(key: Key('video')),
      onToggleCamera: () {},
    )));

    expect(find.byKey(const Key('video')), findsNothing);
    expect(find.byTooltip('Turn camera off'), findsNothing);
  });
}

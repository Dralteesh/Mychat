import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/core/widgets/app_text_field.dart';

void main() {
  testWidgets('زر إظهار كلمة المرور له tooltip يتبدّل مع الحالة', (tester) async {
    final c = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: Scaffold(body: AppTextField(controller: c, label: 'Password', obscure: true)),
    ));
    expect(find.byTooltip('Show password'), findsOneWidget);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(find.byTooltip('Hide password'), findsOneWidget);
  });
}

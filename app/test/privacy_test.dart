import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pu_lite/ui_settings.dart';

void main() {
  testWidgets('从设置打开隐私说明并返回', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.tap(find.text('隐私与使用说明'));
    await tester.pumpAndSettle();
    final logoutSection = find.text('退出登录后');
    await tester.scrollUntilVisible(logoutSection, 150);
    expect(logoutSection, findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
  });
}

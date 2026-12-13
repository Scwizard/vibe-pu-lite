import 'package:flutter_test/flutter_test.dart';
import 'package:pu_lite/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('首次启动进入选择学校页面', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await app.main();
    await tester.pumpAndSettle();
    expect(find.text('选择学校'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pu_lite/lib_appearance.dart';
import 'package:pu_lite/ui_appearance.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // 原生通道在 widget test 里没有实现，挂一个 mock 免得 await 卡住
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('pulite/launcher'),
            (call) async => true);
    await Appearance.instance.load();
  });

  testWidgets('主题颜色：点标准色即切换并写入偏好', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ThemeColorPage()));
    expect(find.text('经典蓝'), findsWidgets);
    await tester.tap(find.text('森系绿'));
    await tester.pumpAndSettle();
    expect(Appearance.instance.themeColor.toARGB32(), 0xFF12B76A);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('appearance_theme_color'), 0xFF12B76A);
    // 换色后弹出重启询问（是/否）
    expect(find.text('已更换主题色'), findsOneWidget);
    expect(find.text('是'), findsOneWidget);
    expect(find.text('否'), findsOneWidget);
    await tester.tap(find.text('否'));
    await tester.pumpAndSettle();
  });

  testWidgets('壁纸参数默认值：遮罩 40% / 卡片 75% / 模糊 1', (tester) async {
    expect(Appearance.instance.wallpaperScrim, closeTo(0.40, 0.001));
    expect(Appearance.instance.surfaceOpacity, closeTo(0.75, 0.001));
    expect(Appearance.instance.wallpaperBlur, closeTo(1, 0.001));
    expect(Appearance.instance.hasCustomTheme, isFalse);
  });

  test('壁纸参数改写后能持久化并恢复', () async {
    await Appearance.instance.setWallpaperScrim(0.5);
    await Appearance.instance.setSurfaceOpacity(0.7);
    await Appearance.instance.setWallpaperBlur(6);
    final fresh = Appearance();
    await fresh.load();
    expect(fresh.wallpaperScrim, closeTo(0.5, 0.001));
    expect(fresh.surfaceOpacity, closeTo(0.7, 0.001));
    expect(fresh.wallpaperBlur, closeTo(6, 0.001));
  });

  testWidgets('应用图标与名称页：选择名称后应用（通道不可用也不崩溃）', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AppIdentityPage()));
    await tester.tap(find.text('第二课堂'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(Appearance.instance.appNameStyle, 1);
  });
}

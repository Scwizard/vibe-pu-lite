import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:pu_lite/lib_wallpaper.dart';
import 'package:pu_lite/main.dart';
import 'package:pu_lite/ui_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.directory);
  final Directory directory;

  @override
  Future<String> getApplicationSupportPath() async => directory.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late PathProviderPlatform original;
  late Uint8List image;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('pu-wallpaper-test-');
    original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(directory);
    SharedPreferences.setMockInitialValues({});
    image = await File('assets/brand/pu_lite_logo.png').readAsBytes();
    await WallpaperStore.instance.load();
  });

  tearDown(() async {
    PathProviderPlatform.instance = original;
    await directory.delete(recursive: true);
  });

  test('壁纸持久保存，替换后仍可恢复，重置删除本地副本', () async {
    final store = WallpaperStore();
    await store.save(image);
    await store.save(image);
    final restored = WallpaperStore();
    await restored.load();
    expect(restored.bytes, orderedEquals(image));
    expect(await Directory('${directory.path}/wallpapers').list().length, 1);
    await restored.save(null);
    await store.load();
    expect(store.bytes, isNull);
    expect(
        await Directory('${directory.path}/wallpapers').list().isEmpty, isTrue);
  });

  test('无效图片不会覆盖已保存壁纸，文件丢失可恢复默认', () async {
    final store = WallpaperStore();
    await store.save(image);
    await expectLater(
        store.save(Uint8List.fromList([1, 2, 3])), throwsA(anything));
    final restored = WallpaperStore();
    await restored.load();
    expect(restored.bytes, orderedEquals(image));
    await Directory('${directory.path}/wallpapers').delete(recursive: true);
    await restored.load();
    expect(restored.bytes, isNull);
  });

  testWidgets('设置可打开壁纸页，空态提供相册选择和恢复默认', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.tap(find.text('自定义壁纸'));
    await tester.pumpAndSettle();
    expect(find.text('从相册选择'), findsOneWidget);
    expect(find.text('恢复默认背景'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
  });

  testWidgets('应用壁纸更新背景，清除后恢复默认主题', (tester) async {
    await tester.runAsync(() => WallpaperStore.instance.save(image));
    await tester.pumpWidget(const PuLiteApp());
    await tester.pumpAndSettle();
    var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.scaffoldBackgroundColor, Colors.transparent);
    expect(
        find.byWidgetPredicate(
            (widget) => widget is Image && widget.image is ResizeImage),
        findsWidgets);
    await tester.runAsync(() => WallpaperStore.instance.save(null));
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.scaffoldBackgroundColor, isNot(Colors.transparent));
    expect(find.text('选择学校'), findsOneWidget);
  });
}

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;

import 'lib_api.dart';
import 'lib_appearance.dart';
import 'lib_launcher_style.dart';
import 'lib_wallpaper.dart';
import 'ui_home.dart';
import 'ui_login.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.s.load();
  await WallpaperStore.instance.load();
  await Appearance.instance.load();
  // 恢复上次选的应用图标 / 名称（读的是 manifest 里预置的 activity-alias）。
  // 不 await：这是纯 UI 层面的切换，失败也不该阻塞启动；
  // 而且在 widget test 的 FakeAsync 里等待平台通道响应会卡住测试。
  LauncherStyle.apply(
      Appearance.instance.iconStyle, Appearance.instance.appNameStyle);
  runApp(const PuLiteApp());
}

class PuLiteApp extends StatefulWidget {
  const PuLiteApp({super.key});

  @override
  State<PuLiteApp> createState() => _PuLiteAppState();
}

class _PuLiteAppState extends State<PuLiteApp> with WidgetsBindingObserver {
  bool _authLost = false;
  bool _showLostTip = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Api.onAuthLost = _handleAuthLost;
    // A session without school binding (left over from an old build) can
    // never authenticate the web — force a clean school-pick + re-login.
    if (Api.s.loggedIn && !Api.sessionOk) {
      Api.s.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('当前登录缺少学校信息，请选择学校后重新登录')));
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Api.onAuthLost = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Proactive token check when returning to foreground
    if (state == AppLifecycleState.resumed && Api.s.loggedIn && !_checking) {
      _checking = true;
      Api.ping().then((ok) {
        _checking = false;
        if (!ok && mounted) _handleAuthLost('');
      });
    }
  }

  /// 401 anywhere -> silently back to login (no scary error dialog)
  void _handleAuthLost(String msg) {
    if (!mounted) return;
    if (!Api.s.loggedIn && !_authLost) return;
    Api.s.clear();
    setState(() {
      _authLost = true;
      _showLostTip = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _showLostTip) {
        _showLostTip = false;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('登录已过期，请重新登录')));
      }
    });
  }

  /// 主题：可以随「主题颜色」设置改变；有壁纸时表面变为半透明。
  ThemeData _buildTheme(Appearance ap, bool hasWallpaper) {
    final scheme = ColorScheme.fromSeed(seedColor: ap.themeColor);
    final surface = Colors.white.withOpacity(ap.surfaceOpacity);
    final surfaceStrong =
        Colors.white.withOpacity((ap.surfaceOpacity + 0.1).clamp(0.0, 1.0));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme.copyWith(
        surface: hasWallpaper ? surface : scheme.surface,
        surfaceContainerLowest: hasWallpaper ? surface : null,
        surfaceContainerLow: hasWallpaper ? surface : null,
        surfaceContainer: hasWallpaper ? surface : null,
        surfaceContainerHigh: hasWallpaper ? surfaceStrong : null,
      ),
      scaffoldBackgroundColor: hasWallpaper ? Colors.transparent : null,
      cardTheme: CardThemeData(
        color: hasWallpaper ? surface : null,
        surfaceTintColor: Colors.transparent,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: hasWallpaper ? surfaceStrong : null,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: hasWallpaper ? 0 : null,
      ),
      // 页面切换动画默认会铺一层 colorScheme.surface 的底色（Android 的
      // FadeForwards/Zoom 过渡），有壁纸时会「动画时突然变白、动画完又透明」。
      // 把过渡底色显式设为透明，动画过程里也能看到壁纸。
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android:
            PredictiveBackPageTransitionsBuilder(fallbackColor: Colors.transparent),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows:
            ZoomPageTransitionsBuilder(backgroundColor: Colors.transparent),
        TargetPlatform.linux:
            ZoomPageTransitionsBuilder(backgroundColor: Colors.transparent),
      }),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: hasWallpaper ? surface : null,
        surfaceTintColor: Colors.transparent,
        // 底部菜单要跟着主题色走：选中项用主题色，未选中用灰。
        // 默认 Material3 在浅色表面上是「墨绿~黑」色，看起来就是黑字。
        indicatorColor: scheme.primary.withOpacity(0.12),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.primary, size: 24);
          }
          return IconThemeData(color: Colors.grey.shade600, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? scheme.primary : Colors.grey.shade600,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: hasWallpaper ? surfaceStrong : null,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: hasWallpaper ? surfaceStrong : null,
        surfaceTintColor: Colors.transparent,
      ),

    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [WallpaperStore.instance, Appearance.instance]),
      builder: (context, _) {
        final wallpaper = WallpaperStore.instance.bytes;
        final ap = Appearance.instance;
        return MaterialApp(
          title: ap.appName,
          debugShowCheckedModeBanner: false,
          theme: _buildTheme(ap, wallpaper != null),
          builder: (context, child) {
            if (wallpaper == null) return child ?? const SizedBox.shrink();
            Widget bg = Image.memory(wallpaper,
                fit: BoxFit.cover,
                cacheWidth: 1440,
                gaplessPlayback: true,
                errorBuilder: (_, error, stack) =>
                    const ColoredBox(color: Colors.white));
            if (ap.wallpaperBlur > 0.01) {
              bg = ClipRect(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                      sigmaX: ap.wallpaperBlur, sigmaY: ap.wallpaperBlur),
                  // 放大一点点，避免模糊后边缘露白
                  child: Transform.scale(scale: 1.12, child: bg),
                ),
              );
            }
            return Stack(fit: StackFit.expand, children: [
              bg,
              // 壁纸上的白色遮罩强度（默认 35%，可由用户在壁纸页调整）
              ColoredBox(color: Colors.white.withOpacity(ap.wallpaperScrim)),
              if (child != null) child,
            ]);
          },
          home: Scaffold(
            body: Api.sessionOk ? const HomeScreen() : const LoginFlow(),
          ),
        );
      },
    );
  }
}

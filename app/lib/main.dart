import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_home.dart';
import 'ui_login.dart';
import 'lib_wallpaper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.s.load();
  await WallpaperStore.instance.load();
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: WallpaperStore.instance,
      builder: (context, _) {
        final wallpaper = WallpaperStore.instance.bytes;
        return MaterialApp(
          title: 'PU-Lite',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
              scaffoldBackgroundColor:
                  wallpaper == null ? null : Colors.transparent,
              colorSchemeSeed: const Color(0xFF2F6BFF),
              useMaterial3: true),
          builder: (context, child) => Stack(fit: StackFit.expand, children: [
            if (wallpaper != null) ...[
              Image.memory(wallpaper,
                  fit: BoxFit.cover,
                  cacheWidth: 1440,
                  gaplessPlayback: true,
                  errorBuilder: (_, error, stack) =>
                      const ColoredBox(color: Colors.white)),
              const ColoredBox(color: Color(0xBFFFFFFF)),
            ],
            if (child != null) child,
          ]),
          home: Scaffold(
            body: Api.sessionOk ? const HomeScreen() : const LoginFlow(),
          ),
        );
      },
    );
  }
}

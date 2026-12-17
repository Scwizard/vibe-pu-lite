import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 一个可选的主题色。
class ThemeChoice {
  const ThemeChoice(this.name, this.color);
  final String name;
  final Color color;
}

/// 标准色板（设置 → 主题颜色 里的几个预设）。
const List<ThemeChoice> kThemeChoices = [
  ThemeChoice('经典蓝', Color(0xFF2F6BFF)),
  ThemeChoice('森系绿', Color(0xFF12B76A)),
  ThemeChoice('紫罗兰', Color(0xFF7C5CFF)),
  ThemeChoice('活力橙', Color(0xFFFF8A00)),
  ThemeChoice('樱花粉', Color(0xFFEF5DA8)),
  ThemeChoice('碧海青', Color(0xFF0EA5A5)),
  ThemeChoice('中国红', Color(0xFFE5484D)),
  ThemeChoice('石墨灰', Color(0xFF475467)),
];

/// 图标样式名称（索引必须与 AndroidManifest 里的 activity-alias 对应）。
const List<String> kIconStyleNames = ['经典蓝', '森系绿', '紫罗兰', '活力橙', '樱花粉', '碧海青'];

/// 图标样式对应的主色（用于预览色点）。
const List<int> kIconStyleColors = [
  0xFF2F6BFF,
  0xFF12B76A,
  0xFF7C5CFF,
  0xFFFF8A00,
  0xFFEF5DA8,
  0xFF0EA5A5,
];

/// 应用显示名称预设（activity-alias 里预置的 label）。
const List<String> kAppNamePresets = ['PU-Lite', '第二课堂', '二课', 'PU Lite'];

/// 全局外观设置：主题色 / 壁纸参数 / 图标与名称。
///
/// 与账号无关，退出登录后仍保留；全部存 SharedPreferences。
class Appearance extends ChangeNotifier {
  static final Appearance instance = Appearance();

  static const _kTheme = 'appearance_theme_color';
  static const _kScrim = 'appearance_wallpaper_scrim';
  static const _kSurface = 'appearance_surface_opacity';
  static const _kBlur = 'appearance_wallpaper_blur';
  static const _kIcon = 'appearance_icon_style';
  static const _kName = 'appearance_app_name';
  static const _kCustomName = 'appearance_custom_app_name';

  Color _themeColor = const Color(0xFF2F6BFF);
  double _scrim = 0.40;
  double _surfaceOpacity = 0.75;
  double _blur = 1;
  int _iconStyle = 0;
  int _appName = 0;
  String _customAppName = '';

  Color get themeColor => _themeColor;

  /// 壁纸上的白色遮罩强度：0 = 原图，1 = 完全盖住。
  double get wallpaperScrim => _scrim;

  /// 卡片 / 输入框等表面的不透明度：1 = 纯白不透明。
  double get surfaceOpacity => _surfaceOpacity;

  /// 壁纸模糊半径（sigma）。
  double get wallpaperBlur => _blur;

  int get iconStyle => _iconStyle;
  int get appNameStyle => _appName;

  /// 自定义名称（用户自己输入的那一个，空串 = 使用预设）。
  String get customAppName => _customAppName;

  /// 应用内显示的名称：自定义优先，其次预设。
  String get appName {
    if (_customAppName.trim().isNotEmpty) return _customAppName.trim();
    return kAppNamePresets[
        _appName < 0 || _appName >= kAppNamePresets.length ? 0 : _appName];
  }

  /// 桌面快捷方式名称：自定义名优先，否则用预设。
  String get launcherName => appName;

  bool get hasCustomTheme =>
      _themeColor.toARGB32() != kThemeChoices.first.color.toARGB32();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final t = p.getInt(_kTheme);
    _themeColor = t != null ? Color(t) : const Color(0xFF2F6BFF);
    _scrim = (p.getDouble(_kScrim) ?? 0.40).clamp(0.0, 1.0);
    _surfaceOpacity = (p.getDouble(_kSurface) ?? 0.75).clamp(0.3, 1.0);
    _blur = (p.getDouble(_kBlur) ?? 1).clamp(0.0, 24.0);
    _iconStyle = (p.getInt(_kIcon) ?? 0).clamp(0, kIconStyleNames.length - 1);
    _appName = (p.getInt(_kName) ?? 0).clamp(0, kAppNamePresets.length - 1);
    _customAppName = p.getString(_kCustomName) ?? '';
    notifyListeners();
  }

  Future<void> setThemeColor(Color c) async {
    if (c.toARGB32() == _themeColor.toARGB32()) return;
    _themeColor = c;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kTheme, c.toARGB32());
  }

  Future<void> resetTheme() => setThemeColor(kThemeChoices.first.color);

  Future<void> setWallpaperScrim(double v) async {
    final n = v.clamp(0.0, 1.0).toDouble();
    if (n == _scrim) return;
    _scrim = n;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kScrim, n);
  }

  Future<void> setSurfaceOpacity(double v) async {
    final n = v.clamp(0.3, 1.0).toDouble();
    if (n == _surfaceOpacity) return;
    _surfaceOpacity = n;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kSurface, n);
  }

  Future<void> setWallpaperBlur(double v) async {
    final n = v.clamp(0.0, 24.0).toDouble();
    if (n == _blur) return;
    _blur = n;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kBlur, n);
  }

  Future<void> setIconStyle(int i) async {
    if (i == _iconStyle) return;
    _iconStyle = i;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kIcon, i);
  }

  Future<void> setAppNameStyle(int i) async {
    if (i == _appName) return;
    _appName = i;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kName, i);
  }

  Future<void> setCustomAppName(String name) async {
    final n = name.trim();
    if (n == _customAppName) return;
    _customAppName = n;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    if (n.isEmpty) {
      await p.remove(_kCustomName);
    } else {
      await p.setString(_kCustomName, n);
    }
  }

  Future<void> resetAppearance() async {
    _themeColor = kThemeChoices.first.color;
    _scrim = 0.40;
    _surfaceOpacity = 0.75;
    _blur = 1;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.remove(_kTheme);
    await p.remove(_kScrim);
    await p.remove(_kSurface);
    await p.remove(_kBlur);
  }
}

/// 当前主题色（随 Appearance 变化）。
Color get kPrimary => Appearance.instance.themeColor;

/// 卡片 / 输入框 / 容器表面的颜色：白色按用户设置的透明度。
Color get kSurface =>
    Colors.white.withOpacity(Appearance.instance.surfaceOpacity);

/// 略淡一档的表面色（用于选中态、输入框填色等）。
Color get kSurfaceSoft =>
    Colors.white.withOpacity((Appearance.instance.surfaceOpacity - 0.12).clamp(0.2, 1.0));

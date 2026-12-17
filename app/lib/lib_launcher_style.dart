import 'package:flutter/services.dart';

/// 应用图标 / 显示名称切换。
///
/// Android 没有运行时改 label / icon 的 API，做法是 manifest 里预置一批
/// activity-alias（每个组合一个：图标样式 × 名称），然后通过
/// PackageManager.setComponentEnabledSetting 启用其中一个、禁用其余的。
/// 这里只负责把 (iconStyle, appNameStyle) 传给原生。
class LauncherStyle {
  static const _ch = MethodChannel('pulite/launcher');

  static Future<bool> apply(int iconStyle, int appNameStyle) async {
    try {
      final ok = await _ch
          .invokeMethod<bool>('setStyle', {'icon': iconStyle, 'name': appNameStyle});
      return ok == true;
    } catch (_) {
      // 运行在非 Android 环境（widget test / 桌面）时静默忽略
      return false;
    }
  }

  /// 自定义名片：在桌面请求固定一个带自定义名字的快捷方式。
  static Future<bool> pinShortcut(String name, int iconStyle) async {
    try {
      final ok = await _ch.invokeMethod<bool>(
          'pinShortcut', {'name': name, 'icon': iconStyle});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// 重启应用（切主题色后的「是/否」里选是时调用）。
  static Future<void> restart() async {
    try {
      await _ch.invokeMethod('restart');
    } catch (_) {
      // 非 Android 环境忽略
    }
  }
}

import 'package:flutter/material.dart';

import 'lib_appearance.dart';

/// 设置类页面的「纸面」：壁纸开启时给内容铺一层比全局遮罩更白一点的
/// 半透明底 + 左右留白，避免设置项文字直接压在花壁纸上导致看不清。
///
/// 注意：里面是 ListTile，必须用 Material 承载（不能用 DecoratedBox 包），
/// 否则 Flutter 会报 "ListTile background color or ink splashes may be invisible"。
class SettingsSurface extends StatelessWidget {
  const SettingsSurface({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      child: Material(
        color: Colors.white.withOpacity(
            (Appearance.instance.surfaceOpacity + 0.06).clamp(0.0, 1.0)),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? const EdgeInsets.symmetric(vertical: 4),
          child: child,
        ),
      ),
    );
  }
}

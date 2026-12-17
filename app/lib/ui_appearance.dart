import 'package:flutter/material.dart';

import 'lib_appearance.dart';
import 'lib_launcher_style.dart';

/// 主题颜色 —— 8 个标准色 + 自定义 HSV 调色。
class ThemeColorPage extends StatefulWidget {
  const ThemeColorPage({super.key});

  @override
  State<ThemeColorPage> createState() => _ThemeColorPageState();
}

class _ThemeColorPageState extends State<ThemeColorPage> {
  Color get _current => Appearance.instance.themeColor;

  Future<void> _pick(Color c) async {
    final changed = c.toARGB32() != _current.toARGB32();
    await Appearance.instance.setThemeColor(c);
    if (mounted) setState(() {});
    if (!changed || !mounted) return;
    // 换主题色后询问是否重启应用（Android 上部分已渲染的页面需要重启后才统一）
    final restart = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('已更换主题色'),
        content: const Text('是否重启应用以应用新主题？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('否')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('是')),
        ],
      ),
    );
    if (restart == true) await LauncherStyle.restart();
  }

  Future<void> _custom() async {
    final c = await showDialog<Color>(
      context: context,
      builder: (_) => _HsvPickerDialog(initial: _current),
    );
    if (c != null) await _pick(c);
  }

  @override
  Widget build(BuildContext context) {
    final cur = _current;
    final isPreset = kThemeChoices.any((t) => t.color.toARGB32() == cur.toARGB32());
    return Scaffold(
      appBar: AppBar(title: const Text('主题颜色')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cur.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: cur, shape: BoxShape.circle),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        isPreset
                            ? kThemeChoices
                                .firstWhere((t) =>
                                    t.color.toARGB32() == cur.toARGB32())
                                .name
                            : '自定义 #${cur.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                  ]),
            ),
            TextButton(
              onPressed: _custom,
              child: const Text('自定义'),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        const Text('标准色',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 14, children: [
          for (final t in kThemeChoices) _swatch(t),
        ]),
        const SizedBox(height: 22),
        Center(
          child: OutlinedButton.icon(
            onPressed: () => _pick(kThemeChoices.first.color),
            icon: const Icon(Icons.restart_alt, size: 18),
            label: const Text('恢复默认蓝色'),
          ),
        ),
        const SizedBox(height: 14),
        Text('会应用到按钮、选中态、图标等界面元素，立即生效并自动保存。',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      ]),
    );
  }

  Widget _swatch(ThemeChoice t) {
    final selected = _current.toARGB32() == t.color.toARGB32();
    return SizedBox(
      width: 64,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _pick(t.color),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: t.color,
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: Colors.black87, width: 3)
                    : null,
              ),
              child: selected
                  ? const Icon(Icons.check, color: Colors.white, size: 22)
                  : null,
            ),
            const SizedBox(height: 5),
            Text(t.name,
                style: TextStyle(
                    fontSize: 11.5,
                    color: selected ? Colors.black87 : Colors.grey.shade700)),
          ]),
        ),
      ),
    );
  }
}

/// 简单的 HSV 调色器：色相 / 饱和度 / 亮度 三条滑杆。
class _HsvPickerDialog extends StatefulWidget {
  const _HsvPickerDialog({required this.initial});
  final Color initial;

  @override
  State<_HsvPickerDialog> createState() => _HsvPickerDialogState();
}

class _HsvPickerDialogState extends State<_HsvPickerDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);

  @override
  Widget build(BuildContext context) {
    final c = _hsv.toColor();
    return AlertDialog(
      title: const Text('自定义主题色'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
              color: c, shape: BoxShape.circle),
        ),
        const SizedBox(height: 8),
        Text('#${c.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 8),
        _row('色相', _hsv.hue, 0, 360,
            (v) => setState(() => _hsv = _hsv.withHue(v))),
        _row('饱和度', _hsv.saturation, 0, 1,
            (v) => setState(() => _hsv = _hsv.withSaturation(v))),
        _row('亮度', _hsv.value, 0.25, 1,
            (v) => setState(() => _hsv = _hsv.withValue(v))),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消')),
        FilledButton(
            onPressed: () => Navigator.of(context).pop(c),
            child: const Text('使用这个颜色')),
      ],
    );
  }

  Widget _row(String label, double value, double min, double max,
      ValueChanged<double> onChanged) {
    return Row(children: [
      SizedBox(
          width: 44,
          child: Text(label, style: const TextStyle(fontSize: 12))),
      Expanded(
        child: Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ),
    ]);
  }
}

/// 应用图标与名称 —— 用 activity-alias 切换桌面上的 label / icon。
class AppIdentityPage extends StatefulWidget {
  const AppIdentityPage({super.key});

  @override
  State<AppIdentityPage> createState() => _AppIdentityPageState();
}

class _AppIdentityPageState extends State<AppIdentityPage> {
  late int _icon = Appearance.instance.iconStyle;
  late int _name = Appearance.instance.appNameStyle;
  late final TextEditingController _custom =
      TextEditingController(text: Appearance.instance.customAppName);
  bool _busy = false;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    setState(() => _busy = true);
    final ap = Appearance.instance;
    final custom = _custom.text.trim();
    await ap.setIconStyle(_icon);
    await ap.setAppNameStyle(_name);
    await ap.setCustomAppName(custom);
    final ok = await LauncherStyle.apply(_icon, _name);
    var pinned = false;
    if (custom.isNotEmpty) {
      pinned = await LauncherStyle.pinShortcut(custom, _icon);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final label = custom.isNotEmpty ? custom : kAppNamePresets[_name];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(!ok
            ? '仅支持 Android 设备切换桌面图标'
            : pinned
                ? '已应用：应用内显示「$label」，并已请求在桌面创建同名快捷方式'
                : '已应用：应用内显示「$label」（桌面名称请用图标别名切换）')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('应用图标与名称')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('图标样式',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 12, children: [
          for (var i = 0; i < kIconStyleNames.length; i++) _iconDot(i),
        ]),
        const SizedBox(height: 22),
        const Text('显示名称',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (var i = 0; i < kAppNamePresets.length; i++)
            ChoiceChip(
              label: Text(kAppNamePresets[i]),
              selected: _name == i && Appearance.instance.customAppName.isEmpty,
              onSelected: (_) {
                _custom.clear();
                setState(() => _name = i);
              },
            ),
        ]),
        const SizedBox(height: 18),
        const Text('自定义名称（应用内 + 桌面快捷方式）',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _custom,
              maxLength: 16,
              decoration: const InputDecoration(
                hintText: '输入你想显示的名字，留空则用上面的预设',
                isDense: true,
                counterText: '',
                border: OutlineInputBorder(),
              ),
              style: const TextStyle(fontSize: 14),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Text('应用内标题与关于页会立即改用这个名字；桌面上的名字需要点「应用」并在桌面放一个快捷方式。',
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
        const SizedBox(height: 24),
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            onPressed: _busy ? null : _apply,
            icon: const Icon(Icons.check),
            label: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text('应用：${_custom.text.trim().isNotEmpty ? _custom.text.trim() : kAppNamePresets[_name]}'),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '说明：图标与名称由 Android 桌面入口（activity-alias）实现。切换后桌面上的旧图标会消失，'
          '新图标可能需要几秒钟刷新，部分桌面会把新图标放到最后一屏。'
          '若桌面仍显示旧图标，返回桌面再回来即可。',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.5),
        ),
      ]),
    );
  }

  Widget _iconDot(int i) {
    final selected = _icon == i;
    final color = Color(kIconStyleColors[i]);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _icon = i),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(14),
            border: selected
                ? Border.all(color: Colors.black87, width: 3)
                : null,
          ),
          child: Icon(
            selected ? Icons.check : Icons.apps,
            color: Colors.white,
            size: 24,
          ),
        ),
        const SizedBox(height: 5),
        Text(kIconStyleNames[i],
            style: TextStyle(
                fontSize: 11.5,
                color: selected ? Colors.black87 : Colors.grey.shade700)),
      ]),
    );
  }
}

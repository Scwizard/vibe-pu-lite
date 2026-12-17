import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'lib_appearance.dart';
import 'lib_wallpaper.dart';

/// 自定义壁纸 —— 选图 + 遮罩 / 卡片透明度 / 模糊 三个参数。
class WallpaperPage extends StatefulWidget {
  const WallpaperPage({super.key});

  @override
  State<WallpaperPage> createState() => _WallpaperPageState();
}

class _WallpaperPageState extends State<WallpaperPage> {
  Uint8List? _preview = WallpaperStore.instance.bytes;
  bool _busy = false;
  String? _error;

  // 本地滑块值（拖动时只刷新预览，松手才落盘）
  late double _scrim = Appearance.instance.wallpaperScrim;
  late double _surface = Appearance.instance.surfaceOpacity;
  late double _blur = Appearance.instance.wallpaperBlur;

  Future<void> _choose() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1440,
          maxHeight: 2560,
          imageQuality: 85,
          requestFullMetadata: false);
      if (image == null) return;
      if (await image.length() > 10 * 1024 * 1024) {
        throw const FormatException('请选择小于 10 MB 的图片');
      }
      final bytes = await image.readAsBytes();
      if (mounted) setState(() => _preview = bytes);
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取图片，请重新选择小于 10 MB 的图片');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(Uint8List? bytes) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await WallpaperStore.instance.save(bytes);
      if (!mounted) return;
      setState(() => _preview = bytes);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(bytes == null ? '已恢复默认背景' : '壁纸已应用')));
    } catch (_) {
      if (mounted) setState(() => _error = '保存失败，请检查图片或存储空间后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('自定义壁纸')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        const Text('选择图片后点击应用。图片仅保存在本机，退出账号后仍保留。'),
        const SizedBox(height: 14),
        // ---------- 预览 ----------
        SizedBox(
          height: 260,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: _preview == null
                ? const ColoredBox(
                    color: Color(0xFFF1F3F8),
                    child: Center(child: Text('当前为默认背景，请从相册选择图片')))
                : Stack(fit: StackFit.expand, children: [
                    if (_blur > 0.01)
                      ImageFiltered(
                        imageFilter: ImageFilter.blur(
                            sigmaX: _blur, sigmaY: _blur),
                        child: Image.memory(_preview!,
                            fit: BoxFit.cover,
                            cacheWidth: 1080,
                            errorBuilder: (_, error, stack) =>
                                const Center(child: Text('图片无法预览，请重新选择'))),
                      )
                    else
                      Image.memory(_preview!,
                          fit: BoxFit.cover,
                          cacheWidth: 1080,
                          errorBuilder: (_, error, stack) =>
                              const Center(child: Text('图片无法预览，请重新选择'))),
                    // 遮罩（透明度由滑块控制）
                    ColoredBox(
                        color: Colors.white.withOpacity(_scrim)),
                    // 一张示例卡片，直观看到「卡片不透明度」
                    Center(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 28),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(_surface),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(children: [
                          Icon(Icons.event, color: kPrimary, size: 20),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('卡片预览',
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600)),
                                  SizedBox(height: 2),
                                  Text('这是卡片在壁纸上的效果',
                                      style: TextStyle(
                                          fontSize: 11, color: Colors.grey)),
                                ]),
                          ),
                        ]),
                      ),
                    ),
                  ]),
          ),
        ),
        const SizedBox(height: 14),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
                onPressed: _busy ? null : _choose,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('从相册选择')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
                onPressed: _busy || _preview == null
                    ? null
                    : () => _save(_preview),
                child: const Text('应用壁纸')),
          ),
        ]),
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => _save(null),
            child: const Text('恢复默认背景'),
          ),
        ),
        const Divider(height: 28),
        const Text('壁纸与透明度',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        _slider(
          label: '遮罩强度',
          hint: '越大壁纸越淡、文字越清楚（默认 40%）',
          value: _scrim,
          min: 0,
          max: 1,
          display: '${(_scrim * 100).round()}%',
          onChanged: (v) => setState(() => _scrim = v),
          onEnd: (v) => Appearance.instance.setWallpaperScrim(v),
        ),
        _slider(
          label: '卡片不透明度',
          hint: '卡片、输入框、底部栏的白色底（默认 75%）',
          value: _surface,
          min: 0.4,
          max: 1,
          display: '${(_surface * 100).round()}%',
          onChanged: (v) => setState(() => _surface = v),
          onEnd: (v) => Appearance.instance.setSurfaceOpacity(v),
        ),
        _slider(
          label: '壁纸模糊',
          hint: '让壁纸更柔和，0 为不模糊（默认 1）',
          value: _blur,
          min: 0,
          max: 24,
          display: _blur < 0.5 ? '关' : '${_blur.round()}',
          onChanged: (v) => setState(() => _blur = v),
          onEnd: (v) => Appearance.instance.setWallpaperBlur(v),
        ),
        const SizedBox(height: 8),
        Text('这些参数立即生效并自动保存，同样适用于已选壁纸。',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      ]),
    );
  }

  Widget _slider({
    required String label,
    required String hint,
    required double value,
    required double min,
    required double max,
    required String display,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onEnd,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: const TextStyle(fontSize: 13.5)),
          const Spacer(),
          Text(display,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: kPrimary)),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
              trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8)),
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: onChanged,
            onChangeEnd: onEnd,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(hint,
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
        ),
      ]),
    );
  }
}

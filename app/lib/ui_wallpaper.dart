import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'lib_wallpaper.dart';

class WallpaperPage extends StatefulWidget {
  const WallpaperPage({super.key});

  @override
  State<WallpaperPage> createState() => _WallpaperPageState();
}

class _WallpaperPageState extends State<WallpaperPage> {
  Uint8List? _preview = WallpaperStore.instance.bytes;
  bool _busy = false;
  String? _error;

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
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('选择图片后点击应用。图片仅保存在本机，退出账号后仍保留。'),
        const SizedBox(height: 16),
        SizedBox(
            height: 300,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _preview == null
                  ? const ColoredBox(
                      color: Color(0xFFF1F3F8),
                      child: Center(child: Text('当前为默认背景，请从相册选择图片')))
                  : Stack(fit: StackFit.expand, children: [
                      Image.memory(_preview!,
                          fit: BoxFit.cover,
                          cacheWidth: 1440,
                          errorBuilder: (_, error, stack) =>
                              const Center(child: Text('图片无法预览，请重新选择'))),
                      const ColoredBox(color: Color(0xBFFFFFFF)),
                      const Center(child: Text('壁纸效果预览')),
                    ]),
            )),
        const SizedBox(height: 16),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error))),
        OutlinedButton.icon(
            onPressed: _busy ? null : _choose,
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('从相册选择')),
        FilledButton(
            onPressed: _busy || _preview == null ? null : () => _save(_preview),
            child: const Text('应用壁纸')),
        TextButton(
            onPressed: _busy ? null : () => _save(null),
            child: const Text('恢复默认背景')),
      ]),
    );
  }
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-wide appearance preference, independent of the signed-in account.
class WallpaperStore extends ChangeNotifier {
  static final instance = WallpaperStore();
  static const _key = 'wallpaper_file';
  Uint8List? _bytes;
  Uint8List? get bytes => _bytes;
  bool _saving = false;

  Future<Directory> _directory() async {
    final root = await getApplicationSupportDirectory();
    return Directory('${root.path}/wallpapers').create(recursive: true);
  }

  Future<void> _validate(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      throw const FormatException('请选择小于 10 MB 的图片');
    }
    final codec = await ui.instantiateImageCodec(bytes,
        targetWidth: 1440, allowUpscaling: false);
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_key);
    _bytes = null;
    if (name != null && RegExp(r'^wallpaper_\d+\.img$').hasMatch(name)) {
      try {
        final directory = await _directory();
        final file = File('${directory.path}/$name');
        if (await file.length() > 10 * 1024 * 1024) {
          throw const FormatException('图片过大');
        }
        final data = await file.readAsBytes();
        await _validate(data);
        _bytes = data;
      } catch (_) {
        // A missing or damaged local image must not prevent app startup.
        await prefs.remove(_key);
      }
    }
    notifyListeners();
  }

  Future<void> save(Uint8List? data) async {
    if (_saving) throw StateError('壁纸正在保存，请稍后重试');
    _saving = true;
    File? candidate;
    try {
      if (data != null) await _validate(data);
      final prefs = await SharedPreferences.getInstance();
      final directory = await _directory();
      String? name;
      if (data != null) {
        name = 'wallpaper_${DateTime.now().microsecondsSinceEpoch}.img';
        candidate = File('${directory.path}/$name');
        await candidate.writeAsBytes(data, flush: true);
      }
      final saved = name == null
          ? await prefs.remove(_key)
          : await prefs.setString(_key, name);
      if (!saved) throw const FileSystemException('无法保存壁纸设置');
      _bytes = data;
      candidate = null;
      notifyListeners();
      // Only remove obsolete images after the preference has been committed.
      try {
        await for (final file in directory.list()) {
          if (file is File &&
              file.uri.pathSegments.last != name &&
              RegExp(r'^wallpaper_\d+\.img$')
                  .hasMatch(file.uri.pathSegments.last)) {
            await file.delete();
          }
        }
      } on FileSystemException {
        // Retry cleanup on the next successful change.
      }
    } finally {
      _saving = false;
      if (candidate != null && await candidate.exists()) {
        await candidate.delete();
      }
    }
  }
}

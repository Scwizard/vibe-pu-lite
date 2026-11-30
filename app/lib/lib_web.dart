import 'package:flutter/services.dart';

/// Opens a URL in the native PU WebView (with the official "Android" JS bridge).
/// [seed] — optional pre-seeded localStorage 'user' JSON literal for the
/// class web (two-phase login, mirrors official store persistence).
class PuWeb {
  static const _ch = MethodChannel('pulite/web');

  static Future<void> open(String url, String title,
      {String? seed, String? token, String? sid}) async {
    try {
      await _ch.invokeMethod('open', {
        'url': url,
        'title': title,
        if (seed != null) 'seed': seed,
        if (token != null) 'token': token,
        if (sid != null) 'sid': sid,
      });
    } catch (_) {}
  }

  /// Official legacy login (Sitelist/login + X-Sign). Returns the legacy
  /// oauth pair {token, secret} or null (no legacy profile / failure).
  static Future<Map<String, String>?> legacyLogin(
      String account, String password) async {
    try {
      final r = await _ch
          .invokeMethod<Map<Object?, Object?>>('legacyLogin', {
        'account': account,
        'password': password,
      });
      if (r == null) return null;
      final t = (r['token'] ?? '').toString();
      if (t.isEmpty) return null;
      return {'token': t, 'secret': (r['secret'] ?? '').toString()};
    } catch (_) {
      return null;
    }
  }

  /// Download an image to the device gallery (native MediaStore).
  /// Returns a user-facing message (Chinese) to show as a snackbar.
  /// 保存内存中的图片（例如渲染出的二维码 PNG）到系统相册。
  static Future<String> saveBytes(List<int> bytes, String name) async {
    try {
      final r = await _ch.invokeMethod<String>(
          'saveBytes', {'bytes': bytes, 'name': name});
      return r ?? '已保存';
    } catch (e) {
      return '保存失败：' + e.toString();
    }
  }

  static Future<String> download(String url) async {
    try {
      final r = await _ch.invokeMethod<String>('download', {'url': url});
      return (r == null || r.isEmpty) ? '已保存到相册' : r;
    } catch (e) {
      return '保存失败：' + e.toString();
    }
  }
}

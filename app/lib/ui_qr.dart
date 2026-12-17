import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'lib_api.dart';
import 'lib_des.dart';
import 'lib_web.dart';
import 'lib_appearance.dart';

class QrPage extends StatefulWidget {
  const QrPage({super.key});

  @override
  State<QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<QrPage> {
  int get _life => (Api.s.qrSeconds > 0 ? Api.s.qrSeconds : 30);
  String? _payload;
  int _left = 30;
  Timer? _tick;
  Timer? _refresh;
  String _status = '正在获取服务器时间…';
  bool _saving = false;

  /// 把当前二维码渲染成 PNG 存进系统相册（走已修好的 MediaStore 通道）
  Future<void> _saveQr() async {
    final payload = _payload;
    if (payload == null) return;
    setState(() => _saving = true);
    try {
      final painter = QrPainter(
        data: payload,
        version: QrVersions.auto,
        gapless: true,
        emptyColor: Colors.white,
        color: Colors.black,
      );
      final data = await painter.toImageData(720,
          format: ui.ImageByteFormat.png);
      if (data == null) throw Exception('渲染失败');
      final name = 'pu_qr_' + DateTime.now().millisecondsSinceEpoch.toString() + '.png';
      final msg = await PuWeb.saveBytes(data.buffer.asUint8List(), name);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：' + e.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _startRefresh();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_left <= 0) {
          _startRefresh();
        } else {
          _left = _left - 1;
        }
      });
    });
  }

  void _startRefresh() {
    _left = _life;
    _refresh?.cancel();
    _refresh = Timer(const Duration(seconds: 0), () async {
      try {
        final ts = await Api.sysTime();
        final plain = 'xyhui://user/' + Api.s.uid + '/' + ts.toString() + '/' + Api.s.userName;
        final enc = puDesEncrypt(plain);
        if (mounted) {
          setState(() {
            _payload = enc;
            _left = _life;
            _status = '服务器时间戳: ' + ts.toString();
          });
        }
      } catch (e) {
        if (mounted) setState(() => _status = '获取时间失败: ' + e.toString());
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('我的二维码',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('二维码自动更新，有效时间 ' + _life.toString() + 's (UID: ' + Api.s.uid + ')',
                  style: const TextStyle(color: Colors.orange, fontSize: 12)),
              const SizedBox(height: 16),
              Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: kSurface,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black12,
                            blurRadius: 8,
                            offset: const Offset(0, 2))
                      ]),
                  child: _payload == null
                      ? const Padding(
                          padding: EdgeInsets.all(48),
                          child: CircularProgressIndicator())
                      : QrImageView(
                          data: _payload!,
                          version: QrVersions.auto,
                          size: 230)),
              const SizedBox(height: 12),
              Text(_status,
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(height: 4),
              Text('剩余有效时间: ' + _left.toString() + 's',
                  style: const TextStyle(
                      color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 18),
              SizedBox(
                height: 44,
                width: 200,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _saveQr,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.download, size: 18),
                  label: const Text('保存二维码到相册',
                      style: TextStyle(fontSize: 13)),
                ),
              ),
              const SizedBox(height: 10),
              const Text('签到员扫这个码给你签到；二维码每 30 秒自动刷新',
                  style: TextStyle(fontSize: 11, color: Colors.grey)),
            ]),
          ),
        ),
      ),
    );
  }
}

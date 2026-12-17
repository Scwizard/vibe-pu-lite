import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'lib_api.dart';
import 'lib_appearance.dart';
import 'lib_des.dart';
import 'ui_sign.dart';

/// 「我的签到码」弹窗：普通参与者点签到后弹出，让签到员 / 负责人扫码。
///
/// 内容与「我的二维码」(ui_qr.dart) 相同：xyhui://user/{uid}/{ts}/{username}
/// 经 DES 加密后画成二维码，每 qrSeconds（默认 30s）自动刷新。
/// 下方保留官方原有的自助入口：定位签到、扫活动签到码。
Future<void> showMySignQr(
  BuildContext context, {
  String activityName = '',
  int? activityId,
  bool signOut = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => MySignQrDialog(
      activityName: activityName,
      activityId: activityId,
      signOut: signOut,
    ),
  );
}

class MySignQrDialog extends StatefulWidget {
  const MySignQrDialog({
    super.key,
    this.activityName = '',
    this.activityId,
    this.signOut = false,
  });

  final String activityName;
  final int? activityId;
  final bool signOut;

  @override
  State<MySignQrDialog> createState() => _MySignQrDialogState();
}

class _MySignQrDialogState extends State<MySignQrDialog> {
  int get _life => (Api.s.qrSeconds > 0 ? Api.s.qrSeconds : 30);
  String? _payload;
  int _left = 30;
  Timer? _tick;
  bool _loading = true;
  String _status = '正在获取服务器时间…';

  @override
  void initState() {
    super.initState();
    _refresh();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_left <= 0) {
        _refresh();
      } else {
        setState(() => _left = _left - 1);
      }
    });
  }

  Future<void> _refresh() async {
    try {
      final ts = await Api.sysTime();
      final plain = 'xyhui://user/' + Api.s.uid + '/' + ts.toString() + '/' +
          Api.s.userName;
      final enc = puDesEncrypt(plain);
      if (!mounted) return;
      setState(() {
        _payload = enc;
        _left = _life;
        _loading = false;
        _status = '每 ${_life} 秒自动刷新';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _status = '获取失败，点击刷新重试';
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('我的签到码'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.activityName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(widget.activityName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.black87)),
            ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _payload == null
                ? const Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator())
                : QrImageView(
                    data: _payload!,
                    version: QrVersions.auto,
                    size: 210),
          ),
          const SizedBox(height: 8),
          Text(_status,
              style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
          Text('剩余 ${_left}s · UID ${Api.s.uid}',
              style: const TextStyle(fontSize: 11.5, color: Colors.orange)),
          const SizedBox(height: 4),
          const Text('请让签到员 / 负责人扫描这个二维码完成签到',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Colors.grey)),
          if (widget.activityId != null) ...[
            const Divider(height: 24),
            Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
              OutlinedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ActivitySignPage(
                            activityId: widget.activityId!,
                            activityName: widget.activityName,
                            signOut: widget.signOut,
                          )));
                },
                child: const Text('定位 / 扫码签到', style: TextStyle(fontSize: 12)),
              ),
              OutlinedButton(
                onPressed: _refresh,
                child: const Text('刷新', style: TextStyle(fontSize: 12)),
              ),
            ]),
          ],
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭')),
      ],
    );
  }
}

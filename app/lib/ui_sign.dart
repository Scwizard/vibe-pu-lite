import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'lib_api.dart';
import 'ui_sign_feedback.dart';
import 'ui_sign_result.dart';

/// 活动签到 —— 对应官方 ActivitySignGpsAct / ScanActivity
///
/// 两条路径（官方同样分两种）：
///  1. 定位签到：POST apis/activity/signInGps  {activityId, signInAddress}
///     —— 官方用高德 SDK 取 address，本客户端由用户填写地点文本，
///        服务端只记录文本，不校验经纬度。
///  2. 扫码签到：二维码内容 xyhui://activity/{activityId}/{timestamp}
///     GET apis/activity/signIn/activity/code
///     ?activityId=&timestamp=&signInAddress=&longitude=&latitude=
///
/// 签到 / 签退由 [signOut] 切换。
class ActivitySignPage extends StatefulWidget {
  const ActivitySignPage({
    super.key,
    required this.activityId,
    this.activityName = '',
    this.signOut = false,
  });

  final int activityId;
  final String activityName;
  final bool signOut;

  @override
  State<ActivitySignPage> createState() => _ActivitySignPageState();
}

class _ActivitySignPageState extends State<ActivitySignPage> {
  late bool _signOut = widget.signOut;
  final _addr = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _addr.dispose();
    super.dispose();
  }

  Future<void> _gps() async {
    final addr = _addr.text.trim();
    if (addr.isEmpty) {
      _toast('请填写签到地点');
      return;
    }
    setState(() => _busy = true);
    try {
      final msg = _signOut
          ? await Api.signOutGps(widget.activityId, addr)
          : await Api.signInGps(widget.activityId, addr);
      if (!mounted) return;
      // 完成签到的消息提示（成功/失败都给出明确结果，不再只有一个 toast）
      final goRecords = await showSignFeedback(
        context,
        ok: true,
        title: _signOut ? '签退成功' : '签到成功',
        subtitle: widget.activityName.isEmpty
            ? '活动 ${widget.activityId}'
            : widget.activityName,
        rows: [
          ['时间', _fmtNow()],
          ['地点', addr],
          ['方式', '定位签到'],
        ],
        message: msg,
        primaryLabel: '查看签到记录',
        secondaryLabel: '好的',
      );
      if (!mounted) return;
      setState(() => _busy = false);
      if (goRecords) {
        Navigator.of(context).pushReplacement(MaterialPageRoute(
            builder: (_) => SignResultPage(activityId: widget.activityId)));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const _QrScanPage()));
    if (raw == null || !mounted) return;
    final parsed = _parse(raw);
    if (parsed == null) {
      _toast('二维码不是活动签到码');
      return;
    }
    final id = parsed[0];
    final ts = parsed[1];
    if (id != widget.activityId.toString()) {
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('活动不一致'),
          content: Text('二维码属于活动 $id，当前活动 ${widget.activityId}。\n'
              '仍要用该码签到吗？'),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('取消')),
            ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('继续')),
          ],
        ),
      );
      if (go != true) return;
    }
    setState(() => _busy = true);
    try {
      final addr = _addr.text.trim();
      final msg = _signOut
          ? await Api.signOutByCode(int.parse(id), ts, address: addr)
          : await Api.signInByCode(int.parse(id), ts, address: addr);
      if (!mounted) return;
      // 扫码成功 → 明确的结果提示（对勾 + 活动 / 时间 / 地点）
      final goRecords = await showSignFeedback(
        context,
        ok: true,
        title: _signOut ? '签退成功' : '签到成功',
        subtitle: widget.activityName.isEmpty
            ? '活动 ${widget.activityId}'
            : widget.activityName,
        rows: [
          ['时间', _fmtNow()],
          ['地点', addr.isEmpty ? '未填写' : addr],
          ['方式', '扫码签到'],
        ],
        message: msg,
        primaryLabel: '查看签到记录',
        secondaryLabel: '好的',
      );
      if (!mounted) return;
      setState(() => _busy = false);
      if (goRecords) {
        Navigator.of(context).pushReplacement(MaterialPageRoute(
            builder: (_) => SignResultPage(activityId: widget.activityId)));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  static String _fmtNow() {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  /// xyhui://activity/{id}/{timestamp}
  List<String>? _parse(String raw) {
    final s = raw.trim();
    final m = RegExp(r'^xyhui://activity/([0-9a-zA-Z]+)/?([^/]*)/?')
        .firstMatch(s);
    if (m == null) return null;
    final id = m.group(1) ?? '';
    final ts = m.group(2) ?? '';
    if (id.isEmpty) return null;
    return [id, ts];
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final title = _signOut ? '签退' : '签到';
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => SignResultPage(activityId: widget.activityId))),
            child: const Text('记录', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.activityName.isNotEmpty)
          Text(widget.activityName,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('签到'), icon: Icon(Icons.login)),
            ButtonSegment(
                value: true, label: Text('签退'), icon: Icon(Icons.logout)),
          ],
          selected: {_signOut},
          onSelectionChanged: (v) => setState(() => _signOut = v.first),
        ),
        const SizedBox(height: 18),
        const Text('当前地点',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: _addr,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: '填写所在位置，例如：行知楼 B203',
            isDense: true,
          ),
          style: const TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _busy ? null : _gps,
            icon: const Icon(Icons.place_outlined),
            label: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text('定位$title'),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text('扫码$title'),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '· 定位$title会记录你填写的地点文本；\n'
          '· 扫码$title需要扫描主办方展示的签到码\n'
          '  （xyhui://activity/活动ID/时间戳）；\n'
          '· $title时间以服务端记录为准，可在“签到记录”查看。',
          style: const TextStyle(fontSize: 12, color: Colors.grey, height: 1.7),
        ),
      ]),
    );
  }
}

/// 极简扫码页：只回传第一条识别结果
class _QrScanPage extends StatefulWidget {
  const _QrScanPage();

  @override
  State<_QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<_QrScanPage> {
  final MobileScannerController _ctrl = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('扫描签到码')),
      body: Stack(children: [
        MobileScanner(
          controller: _ctrl,
          onDetect: (capture) {
            if (_handled) return;
            for (final b in capture.barcodes) {
              final v = b.rawValue;
              if (v != null && v.isNotEmpty) {
                _handled = true;
                Navigator.of(context).pop(v);
                return;
              }
            }
          },
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                borderRadius: BorderRadius.circular(8)),
            child: const Text('将签到二维码放入取景框',
                style: TextStyle(color: Colors.white, fontSize: 13)),
          ),
        ),
      ]),
    );
  }
}

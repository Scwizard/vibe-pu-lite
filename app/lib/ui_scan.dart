import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'lib_api.dart';
import 'lib_des.dart';
import 'ui_sign_feedback.dart';
import 'lib_web.dart';
import 'ui_profile_user.dart';

/// QR scanner (camera) — decodes PU user QRs, URLs and raw text.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final MobileScannerController _controller = MobileScannerController();
  String? _result;
  String? _decoded; // DES-decrypted payload (official: DesUtil.decrypt)
  // 签到员 mode: non-empty = this account may check students in
  List<Map<String, dynamic>> _staffEvents = [];
  bool _staffLoaded = false;
  String? _lastSignUid;

  @override
  void initState() {
    super.initState();
    // auth check on entry; 401 is handled globally (silent -> login)
    Api.ping();
    Api.canSignList().then((l) {
      if (mounted) setState(() {
        _staffEvents = l;
        _staffLoaded = true;
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_result != null) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v != null && v.isNotEmpty) {
        String? dec;
        // Official scan: anything not an http(s) URL is DES-encrypted
        // (QRCodeScanActivity.onScanQRCodeSuccess -> DesUtil.decrypt)
        if (!v.startsWith('http://') && !v.startsWith('https://')) {
          dec = puDesDecrypt(v);
          if (dec != null && !dec.startsWith('xyhui://')) dec = null;
        }
        setState(() {
          _result = v;
          _decoded = dec;
        });
        return;
      }
    }
  }

  /// 扫到活动签到码后，学生自助签到/签退（apis/activity/signIn|signOut/…/code）
  Future<void> _selfSign(String id, String ts, bool signOut) async {
    final aid = int.tryParse(id);
    if (aid == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('活动码格式不正确')));
      return;
    }
    try {
      final msg = signOut
          ? await Api.signOutByCode(aid, ts)
          : await Api.signInByCode(aid, ts);
      if (!mounted) return;
      await showSignFeedback(
        context,
        ok: true,
        title: signOut ? '签退成功' : '签到成功',
        subtitle: '活动 $aid',
        rows: [
          ['时间', _nowText()],
          ['方式', '扫码签到'],
        ],
        message: msg,
        primaryLabel: '好的',
      );
      if (mounted) _close();
    } catch (e) {
      if (!mounted) return;
      await showSignFeedback(
        context,
        ok: false,
        title: signOut ? '签退失败' : '签到失败',
        subtitle: '活动 $aid',
        message: e.toString().replaceFirst('Exception: ', ''),
        primaryLabel: '知道了',
      );
    }
  }

  String _nowText() {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  String _fmtTs(int sec) {
    final d = DateTime.fromMillisecondsSinceEpoch(sec * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return d.year.toString() +
        '-' + two(d.month) +
        '-' + two(d.day) +
        ' ' + two(d.hour) +
        ':' + two(d.minute) +
        ':' + two(d.second);
  }

  void _close() {
    setState(() {
      _result = null;
      _decoded = null;
    });
  }

  void _copy(String v) {
    Clipboard.setData(ClipboardData(text: v));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已复制')));
  }

  Widget _actBtn(String label, VoidCallback tap) {
    return OutlinedButton(onPressed: tap, child: Text(label));
  }

  /// 签到员 dialog: pick one of my scannable events + 签到/签退, then call
  /// the check-in API with the student's uid from the QR (official
  /// ScanActivity -> apis/activity/signIn|signOut {activityId, mid}).
  Future<void> _showSignDialog(String uid, String name, int? ts) async {
    if (uid.isEmpty) return;
    int? eventId;
    String eventName = '';
    bool signOut = false;
    if (ts != null) {
      final now = await Api.sysTime();
      final diff = (now - ts).abs();
      if (diff > 30) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('此二维码已失效（偏差 $diff 秒，超过 30 秒），请让学生刷新后再扫')));
        return;
      }
    }
    showDialog(
        context: context,
        builder: (ctx) {
          return StatefulBuilder(
              builder: (bctx, setDlg) {
                List<DropdownMenuItem<int?>> items = [];
                final names = <int, String>{};
                for (final e in _staffEvents) {
                  final id = int.tryParse(
                      (e['id'] ?? e['activityId'] ?? '').toString()) ?? 0;
                  if (id == 0) continue;
                  final nm = (e['name'] ?? e['title'] ?? '活动$id').toString();
                  names[id] = nm;
                  items.add(DropdownMenuItem(
                      value: id,
                      child: Text(nm,
                          overflow: TextOverflow.ellipsis)));
                }
                if (eventId == null && items.isNotEmpty) {
                  eventId = items.first.value;
                  eventName = names[eventId] ?? '';
                }
                return AlertDialog(
                    title: Text('扫码签到：$name（UID $uid）'),
                    content: SizedBox(
                        width: 320,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          if (items.isEmpty)
                            const Text('未获取到可签到活动',
                                style: TextStyle(fontSize: 13)),
                          if (items.isNotEmpty)
                            DropdownButton<int?>(
                                value: eventId,
                                isExpanded: true,
                                hint: const Text('选择活动'),
                                items: items,
                                onChanged: (v) {
                                  if (v == null) return;
                                  setDlg(() {
                                    eventId = v;
                                    eventName = names[v] ?? '';
                                  });
                                }),
                          const SizedBox(height: 12),
                          Row(children: [
                            Radio<bool>(
                                value: false,
                                groupValue: signOut,
                                onChanged: (v) => setDlg(() => signOut = v ?? false)),
                            const Text('签到'),
                            const SizedBox(width: 16),
                            Radio<bool>(
                                value: true,
                                groupValue: signOut,
                                onChanged: (v) => setDlg(() => signOut = v ?? false)),
                            const Text('签退'),
                          ]),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('取消')),
                      FilledButton(
                          onPressed: eventId == null
                              ? null
                              : () async {
                                  final id = eventId!;
                                  final en = eventName;
                                  Navigator.of(ctx).pop();
                                  if (_lastSignUid == uid) {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                            content:
                                                Text('该学员刚已签到，请勿重复操作')));
                                    return;
                                  }
                                  final messenger = ScaffoldMessenger.of(context);
                                  messenger.showSnackBar(const SnackBar(
                                      content: Text('正在签到...')));
                                  try {
                                    final m =
                                        await Api.scanSign(id, uid, signOut);
                                    final code = m['code'] == null
                                        ? ''
                                        : m['code'].toString();
                                    final msg = (m['message'] ?? m['msg'] ?? '')
                                        .toString();
                                    _lastSignUid = uid;
                                    messenger.hideCurrentSnackBar();
                                    final ok = code == '0';
                                    if (!mounted) return;
                                    // 签到员侧的结果提示：绿勾 / 红叹 + 学员 + 活动 + 时间，
                                    // 成功时 2.6s 自动关闭，方便连续扫码
                                    await showSignFeedback(
                                      context,
                                      ok: ok,
                                      title: ok
                                          ? (signOut ? '签退成功' : '签到成功')
                                          : (signOut ? '签退失败' : '签到失败'),
                                      subtitle: name.isEmpty ? 'UID $uid' : name,
                                      rows: [
                                        ['活动', en],
                                        ['UID', uid],
                                        ['时间', _nowText()],
                                      ],
                                      message: msg,
                                      primaryLabel: ok ? '继续扫码' : '知道了',
                                      autoClose: ok
                                          ? const Duration(milliseconds: 2600)
                                          : null,
                                    );
                                    if (!mounted) return;
                                    if (ok) _close();
                                  } catch (e) {
                                    messenger.hideCurrentSnackBar();
                                    if (!mounted) return;
                                    await showSignFeedback(
                                      context,
                                      ok: false,
                                      title: '签到失败',
                                      subtitle: name.isEmpty ? 'UID $uid' : name,
                                      rows: [
                                        ['活动', en],
                                        ['UID', uid],
                                      ],
                                      message: e
                                          .toString()
                                          .replaceFirst('Exception: ', ''),
                                      primaryLabel: '知道了',
                                    );
                                  }
                                },
                          child: Text(signOut ? '确认签退' : '确认签到')),
                    ]);
              });
        });
  }

  Widget _resultView() {
    // use the decrypted payload for classification (official behavior);
    // raw encrypted string is kept visible as 原始内容
    final raw = _decoded ?? _result!;
    // Official scan: exactly three cases (QRCodeScanActivity):
    //  1) xyhui://user/<uid>/<ts>/<name> -> 25s validity -> profile page
    //  2) xyhui://<type>/<id>...         -> event (check-in) code
    //  3) http(s)/www URL                -> open in webview
    if (raw.startsWith('xyhui://user/')) {
      final parts = raw.substring('xyhui://user/'.length).split('/');
      final uid = parts.isNotEmpty ? parts.first : '';
      final ts = parts.length > 1 ? int.tryParse(parts[1]) : null;
      final name = parts.length > 2 ? parts[2] : '';
      return _ResultCard(
        title: 'PU 用户二维码',
        rows: [
          ['用途', '加好友 / 查看主页'],
          ['UID', uid],
          ['用户名', name],
          ['时间戳', ts != null ? '$ts (${_fmtTs(ts)})' : '—'],
          if (_decoded != null && _decoded != _result)
            ['原始内容', _result!],
        ],
        extra: ts != null
            ? Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FutureBuilder<int>(
                  future: Api.sysTime(),
                  builder: (c, snap) {
                    if (!snap.hasData) return const SizedBox.shrink();
                    final diff = (snap.data! - ts).abs();
                    final ok = diff <= 25; // official threshold: 25s
                    return Text(
                        ok
                            ? '✓ 二维码有效（偏差 $diff 秒）'
                            : '此二维码已失效（偏差 $diff 秒，超过 25 秒）',
                        style: TextStyle(
                            fontSize: 12,
                            color: ok ? Colors.green : Colors.red));
                  },
                ),
              )
            : null,
        actions: [
          if (uid.isNotEmpty)
            _actBtn('查看主页', () {
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => UserProfilePage(uid: uid, name: name)));
            }),
          if (uid.isNotEmpty && _staffLoaded && _staffEvents.isNotEmpty)
            _actBtn('扫码签到', () => _showSignDialog(uid, name, ts)),
          _actBtn('复制', () => _copy(raw)),
          _actBtn('关闭', _close),
        ],
      );
    }
    if (raw.startsWith('xyhui://')) {
      final rest = raw.substring('xyhui://'.length);
      final parts = rest.split('/');
      final type = parts.isNotEmpty ? parts.first : '';
      final id = parts.length > 1 ? parts[1] : '';
      return _ResultCard(
        title: '活动/事件二维码',
        rows: [
          ['用途', type == 'activity' ? '活动签到 / 签退' : '活动事件码'],
          ['类型', type],
          ['ID', id],
        ],
        extra: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                type == 'activity'
                    ? '这是活动签到码，点「立即签到」可直接完成签到'
                    : '活动事件码，请在对应活动详情页完成签到',
                style: const TextStyle(fontSize: 12, color: Colors.orange))),
        actions: [
          if (type == 'activity')
            _actBtn('立即签到', () {
              final ts = parts.length > 2 ? parts[2] : '';
              _selfSign(id, ts, false);
            }),
          if (type == 'activity')
            _actBtn('立即签退', () {
              final ts = parts.length > 2 ? parts[2] : '';
              _selfSign(id, ts, true);
            }),
          _actBtn('复制', () => _copy(raw)),
          _actBtn('关闭', _close),
        ],
      );
    }
    final isUrl = raw.startsWith('http://') || raw.startsWith('http');
    if (isUrl) {
      return _ResultCard(
        title: '网页链接',
        rows: [
          ['用途', '打开网页'],
          ['链接', raw],
        ],
        actions: [
          _actBtn('打开', () => PuWeb.open(raw, '网页')),
          _actBtn('复制', () => _copy(raw)),
          _actBtn('关闭', _close),
        ],
      );
    }
    return _ResultCard(
      title: _decoded == null ? '未识别的二维码' : '二维码（未匹配PU用途）',
      rows: [
        ['用途', '非PU二维码，显示原始内容'],
        ['内容', raw],
        if (_decoded != null)
          ['解密结果', _decoded!],
      ],
      actions: [
        _actBtn('复制', () => _copy(raw)),
        _actBtn('关闭', _close),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (c, err) {
                final denied =
                    err.errorCode == MobileScannerErrorCode.permissionDenied;
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                        mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          denied ? Icons.no_photography : Icons.error_outline,
                          size: 56,
                          color: Colors.white70),
                      const SizedBox(height: 14),
                      Text(
                          denied
                              ? '未获得相机权限，请在系统设置中允许本应用使用相机'
                              : '相机启动失败：' + err.errorCode.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 14)),
                      const SizedBox(height: 14),
                      OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white),
                          onPressed: () {
                            setState(() => _result = null);
                          },
                          child: const Text('关闭')),
                    ]),
                  ),
                );
              },
            ),
          ),
          if (_result != null) Positioned.fill(child: _resultView()),
        ]),
      ),
      floatingActionButton: _result == null
          ? FloatingActionButton(
              backgroundColor: Colors.white24,
              onPressed: () => Navigator.of(context).pop(),
              child: const Icon(Icons.close))
          : null,
    );
  }
}

class _ResultCard extends StatelessWidget {
  final String title;
  final List<List<String>> rows;
  final Widget? extra;
  final List<Widget> actions;
  const _ResultCard(
      {required this.title,
      required this.rows,
      required this.actions,
      this.extra});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                          width: 64,
                          child: Text(r[0],
                              style: const TextStyle(
                                  fontSize: 13, color: Colors.grey))),
                      Expanded(
                          child: Text(r[1],
                              style: const TextStyle(fontSize: 13),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis)),
                    ]),
              ),
            if (extra != null) extra!,
            const SizedBox(height: 8),
            Wrap(spacing: 10, children: actions),
          ]),
        ),
      ),
    );
  }
}

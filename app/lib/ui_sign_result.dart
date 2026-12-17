import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_appearance.dart';

/// 签到记录 — 官方 ActivitySignResultAct
/// 接口：POST apis/activity/sign/result {activityId}
/// 返回：isSignIn/signInTime/signInAddress/signInRemark,
///       isSignOut/signOutTime/signOutAddress/signOutRemark,
///       isMidSign/midSignList, multiSign/multiSignCount/multiSignOkCount
class SignResultPage extends StatefulWidget {
  const SignResultPage({super.key, required this.activityId});
  final int activityId;

  @override
  State<SignResultPage> createState() => _SignResultPageState();
}

class _SignResultPageState extends State<SignResultPage> {
  Map<String, dynamic> _m = const {};
  bool _loading = true;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = '';
    });
    try {
      final m = await Api.signResult(widget.activityId);
      if (!mounted) return;
      setState(() {
        _m = m;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  static bool _on(dynamic v) => (v ?? 0).toString() == '1';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('签到记录')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err.isNotEmpty
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.error_outline,
                      size: 44, color: Colors.red.shade300),
                  const SizedBox(height: 10),
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: Text(_err,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.red, fontSize: 12))),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: _load, child: const Text('重试')),
                ]))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      _statusCard(
                        title: '签到',
                        on: _on(_m['isSignIn']),
                        time: (_m['signInTime'] ?? '').toString(),
                        addr: (_m['signInAddress'] ?? '').toString(),
                        remark: (_m['signInRemark'] ?? '').toString(),
                        color: const Color(0xFF12B76A),
                      ),
                      const SizedBox(height: 10),
                      _statusCard(
                        title: '签退',
                        on: _on(_m['isSignOut']),
                        time: (_m['signOutTime'] ?? '').toString(),
                        addr: (_m['signOutAddress'] ?? '').toString(),
                        remark: (_m['signOutRemark'] ?? '').toString(),
                        color: kPrimary,
                      ),
                      const SizedBox(height: 10),
                      ..._midway(),
                      ..._multi(),
                      const SizedBox(height: 8),
                      const Text(
                        '签到数据由主办方设定（扫码 / 定位 / 口令）。'
                        '未记录时间表示该环节尚未完成。',
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey, height: 1.6),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _statusCard({
    required String title,
    required bool on,
    required String time,
    required String addr,
    required String remark,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(on ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20, color: on ? color : Colors.grey.shade400),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: (on ? color : Colors.grey).withOpacity(0.12),
                borderRadius: BorderRadius.circular(10)),
            child: Text(on ? '已完成' : '未完成',
                style: TextStyle(
                    fontSize: 11, color: on ? color : Colors.grey)),
          ),
        ]),
        if (time.isNotEmpty) ...[
          const SizedBox(height: 10),
          _kv(Icons.schedule, '时间', time),
        ],
        if (addr.isNotEmpty) _kv(Icons.location_on_outlined, '地点', addr),
        if (remark.isNotEmpty) _kv(Icons.notes, '备注', remark),
      ]),
    );
  }

  Widget _kv(IconData icon, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 13, color: Colors.grey),
        const SizedBox(width: 5),
        SizedBox(
            width: 34,
            child: Text(k,
                style: const TextStyle(fontSize: 12, color: Colors.grey))),
        Expanded(
            child: Text(v, style: const TextStyle(fontSize: 12.5))),
      ]),
    );
  }

  List<Widget> _midway() {
    if (!_on(_m['isMidSign'])) return const [];
    final list = ((_m['midSignList'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    if (list.isEmpty) return const [];
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200)),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('中途签到',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final m in list)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    const Icon(Icons.check, size: 14, color: Color(0xFF12B76A)),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(
                            (m['name'] ?? m['title'] ?? m['remark'] ?? '中途签到')
                                .toString(),
                            style: const TextStyle(fontSize: 13))),
                    Text((m['createdAt'] ?? m['time'] ?? '').toString(),
                        style: const TextStyle(
                            fontSize: 11, color: Colors.grey)),
                  ]),
                ),
            ]),
      ),
      const SizedBox(height: 10),
    ];
  }

  List<Widget> _multi() {
    if (!_on(_m['multiSign'])) return const [];
    final ok = (_m['multiSignOkCount'] ?? 0).toString();
    final all = (_m['multiSignCount'] ?? 0).toString();
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200)),
        child: Row(children: [
          Icon(Icons.qr_code_scanner,
              size: 18, color: kPrimary),
          const SizedBox(width: 8),
          const Text('多次签到',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const Spacer(),
          Text('$ok / $all',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: kPrimary)),
        ]),
      ),
      const SizedBox(height: 10),
    ];
  }
}

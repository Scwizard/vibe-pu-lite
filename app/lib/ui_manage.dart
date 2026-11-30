import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity.dart';
import 'ui_scan.dart';

/// 我管理的活动 —— 官方 ActivityManageAct（apis/myManageEvent/list）
///
/// 只有活动的发起人 / 管理员 / 签到员能看到内容；普通账号返回空列表。
/// 每个活动都带「去签到」，直接进签到员扫码页（ScanPage 内含签到员模式）。
class ManagePage extends StatefulWidget {
  const ManagePage({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<ManagePage> createState() => _ManagePageState();
}

class _ManagePageState extends State<ManagePage>
    with SingleTickerProviderStateMixin {
  // 官方 tab：0 全部 / 1 待审核 / 2 未开始 / 3 进行中 / 4 待完结 / 5 已完结
  static const _tabs = [
    [0, '全部'],
    [1, '待审核'],
    [2, '未开始'],
    [3, '进行中'],
    [4, '待完结'],
    [5, '已完结'],
  ];

  late final TabController _tc = TabController(
      length: _tabs.length, vsync: this, initialIndex: widget.initialTab);

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我管理的活动'),
        actions: [
          IconButton(
            tooltip: '签到员扫码',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ScanPage())),
          ),
        ],
        bottom: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final t in _tabs) Tab(text: t[1] as String)],
        ),
      ),
      body: TabBarView(
        controller: _tc,
        children: [
          for (final t in _tabs) _ManageTab(type: t[0] as int),
        ],
      ),
    );
  }
}

class _ManageTab extends StatefulWidget {
  const _ManageTab({required this.type});
  final int type;

  @override
  State<_ManageTab> createState() => _ManageTabState();
}

class _ManageTabState extends State<_ManageTab>
    with AutomaticKeepAliveClientMixin {
  final List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _more = true;
  String _err = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _page = 1;
      _more = true;
      _err = '';
    }
    if (!_more && !reset) return;
    setState(() => _loading = true);
    try {
      final r = await Api.myManageEvents(type: widget.type, page: _page);
      final list = (r['list'] as List).cast<Map<String, dynamic>>();
      final pi = (r['pageInfo'] as Map).cast<String, dynamic>();
      final total = int.tryParse((pi['total'] ?? 1).toString()) ?? 1;
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(list);
        _more = _page < total && list.isNotEmpty;
        if (list.isNotEmpty) _page++;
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.dashboard_customize_outlined,
              size: 46, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 30),
            child: Text(
                _err.isEmpty
                    ? '没有你管理的活动\n（只有发起人 / 管理员 / 签到员才有内容）'
                    : _err,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12.5, color: Colors.grey, height: 1.6)),
          ),
          if (_err.isNotEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton(
                onPressed: () => _load(reset: true),
                child: const Text('重试')),
          ],
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 200) _load();
          return false;
        },
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: _items.length + (_more ? 1 : 0),
          itemBuilder: (c, i) {
            if (i >= _items.length) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                    child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))),
              );
            }
            return _card(_items[i]);
          },
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> a) {
    final id = a['id'] as int? ?? 0;
    final logo = (a['logo'] ?? '').toString();
    final name = (a['name'] ?? '').toString();
    final start = (a['startTime'] ?? '').toString();
    final join = (a['joinUserCount'] ?? 0).toString();
    final signIn = (a['signInUserCount'] ?? 0).toString();
    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ActivityDetailPage(id: id))),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: logo.isEmpty
                      ? Container(
                          color: Colors.blueGrey.shade100,
                          child: const Icon(Icons.event,
                              color: Colors.blueGrey, size: 20))
                      : Image.network(logo, fit: BoxFit.cover,
                          errorBuilder: (c, o, s) => Container(
                              color: Colors.blueGrey.shade100,
                              child: const Icon(Icons.event,
                                  color: Colors.blueGrey, size: 20))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name.isEmpty ? '活动' : name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(start,
                          style: const TextStyle(
                              fontSize: 11.5, color: Colors.grey)),
                    ]),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Text('报名 $join · 已签到 $signIn',
                style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
            const Spacer(),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ScanPage())),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size(64, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 10)),
              child: const Text('去签到', style: TextStyle(fontSize: 12)),
            ),
          ]),
        ]),
      ),
    );
  }
}

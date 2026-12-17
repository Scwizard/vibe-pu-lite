import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity.dart';
import 'ui_activity_card.dart';
import 'lib_appearance.dart';

/// 我的活动 — 官方 MyActivityAct：
///   tabs = 报名待审核(5) / 未开始(1) / 进行中(2) / 已结束(3) / 已完结(4)
///   接口 = POST apis/activity/myList/new {type,page,limit}
class MyActivityPage extends StatefulWidget {
  const MyActivityPage({super.key, this.initialTab = 0});

  /// 0..4（顺序与官方页签一致）
  final int initialTab;

  @override
  State<MyActivityPage> createState() => _MyActivityPageState();
}

class _MyActivityPageState extends State<MyActivityPage>
    with SingleTickerProviderStateMixin {
  static const _tabs = [
    [5, '报名待审核'],
    [1, '未开始'],
    [2, '进行中'],
    [3, '已结束'],
    [4, '已完结'],
  ];
  late final TabController _tc =
      TabController(length: _tabs.length, vsync: this,
          initialIndex: widget.initialTab.clamp(0, _tabs.length - 1));

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的活动'),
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
          for (final t in _tabs) _MyActivityTab(type: t[0] as int),
        ],
      ),
    );
  }
}

class _MyActivityTab extends StatefulWidget {
  const _MyActivityTab({required this.type});
  final int type;

  @override
  State<_MyActivityTab> createState() => _MyActivityTabState();
}

class _MyActivityTabState extends State<_MyActivityTab>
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
      final r = await Api.myActivityList(type: widget.type, page: _page);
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

  /// 官方 ActivityInfoEntity.joinStatus: 0 未报名 / 1 报名审核中 / 2 报名成功 / 3 签到流程不可取消
  Widget? _chip(Map<String, dynamic> a) {
    if (widget.type != 5) return null;
    final js = int.tryParse((a['joinStatus'] ?? 0).toString()) ?? 0;
    final rule = (a['ruleName'] ?? '').toString();
    final text = js == 1 ? '审核中' : (js == 2 ? '已通过' : '待审核');
    final color = js == 2
        ? const Color(0xFF12B76A)
        : (js == 1 ? const Color(0xFFFF8A00) : kPrimary);
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(4)),
        child:
            Text(text, style: TextStyle(fontSize: 10, color: color)),
      ),
      if (rule.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(rule,
              style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ),
    ]);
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
          Icon(Icons.event_note_outlined,
              size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(_err.isEmpty ? '这里还没有活动' : _err,
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
          if (_err.isNotEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton(
                onPressed: () => _load(reset: true), child: const Text('重试')),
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
            final a = _items[i];
            return ActivityCard(
              a: a,
              trailing: _chip(a),
              onTap: () {
                final id = int.tryParse((a['id'] ?? '').toString());
                if (id == null) return;
                Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ActivityDetailPage(id: id)));
              },
            );
          },
        ),
      ),
    );
  }
}

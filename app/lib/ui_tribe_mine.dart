import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_tribe.dart';
import 'ui_tribe_detail.dart';
import 'lib_appearance.dart';

/// 我的部落 — 官方 MyLutTribeAct
/// 接口：POST apis/tribe/myList {type:int,page,limit}
/// type 实测必须为 JSON number（字符串会 500 type mismatch）
class MyTribePage extends StatefulWidget {
  const MyTribePage({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<MyTribePage> createState() => _MyTribePageState();
}

class _MyTribePageState extends State<MyTribePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tc = TabController(
      length: 2, vsync: this, initialIndex: widget.initialTab);

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的部落'),
        actions: [
          IconButton(
            tooltip: '发现部落',
            icon: const Icon(Icons.travel_explore),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const FindTribePage())),
          ),
        ],
        bottom: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [Tab(text: '已加入'), Tab(text: '我管理')],
        ),
      ),
      body: TabBarView(
        controller: _tc,
        children: const [_MyTribeTab(type: 1), _MyTribeTab(type: 2)],
      ),
    );
  }
}

class _MyTribeTab extends StatefulWidget {
  const _MyTribeTab({required this.type});
  final int type;

  @override
  State<_MyTribeTab> createState() => _MyTribeTabState();
}

class _MyTribeTabState extends State<_MyTribeTab>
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
      final r = await Api.tribeMyList(type: widget.type, page: _page);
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
          Icon(Icons.groups_outlined, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(_err.isEmpty ? '还没有部落' : _err,
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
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
            return _tribeCard(_items[i]);
          },
        ),
      ),
    );
  }

  Widget _tribeCard(Map<String, dynamic> m) {
    final logo = (m['logo'] ?? '').toString();
    final name = (m['name'] ?? '').toString();
    final typeName = (m['typeName'] ?? '').toString();
    final college = (m['college'] ?? '').toString();
    final members = (m['memberCount'] ?? m['userCount'] ?? '').toString();
    final active = (m['activeNum'] ?? '').toString();
    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => TribeDetailPage(id: m['id'] as int? ?? 0))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 52,
                height: 52,
                child: logo.isEmpty
                    ? Container(
                        color: Colors.blueGrey.shade100,
                        child: const Icon(Icons.groups, color: Colors.blueGrey))
                    : Image.network(logo, fit: BoxFit.cover,
                        errorBuilder: (c, o, s) => Container(
                            color: Colors.blueGrey.shade100,
                            child: const Icon(Icons.groups,
                                color: Colors.blueGrey))),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child:
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name.isEmpty ? '部落' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text([typeName, college].where((e) => e.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 11.5, color: Colors.grey)),
                if (members.isNotEmpty || active.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                      [if (members.isNotEmpty) '$members 人',
                       if (active.isNotEmpty) '活力 $active'].join('  ·  '),
                      style: TextStyle(
                          fontSize: 11, color: kPrimary)),
                ],
              ]),
            ),
            const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
          ]),
        ),
      ),
    );
  }
}

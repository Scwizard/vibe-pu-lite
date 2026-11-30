import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity.dart';
import 'ui_activity_card.dart';

/// 我的收藏 — 官方 MyCollectAct（活动收藏）
/// 官方接口：GET apis/activity/collect/list?page&limit（collect/del 取消）
class CollectPage extends StatefulWidget {
  const CollectPage({super.key});

  @override
  State<CollectPage> createState() => _CollectPageState();
}

class _CollectPageState extends State<CollectPage> {
  final List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _more = true;
  String _err = '';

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
      final r = await Api.collectList(page: _page);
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

  Future<void> _remove(Map<String, dynamic> a) async {
    final id = int.tryParse((a['id'] ?? '').toString());
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('取消收藏'),
        content: Text('不再收藏「${a['name'] ?? '该活动'}」？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('再想想')),
          ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('取消收藏')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.collectDel(id);
      if (!mounted) return;
      setState(() => _items.remove(a));
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已取消收藏')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('操作失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('我的收藏')),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.star_border,
                      size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text(_err.isEmpty ? '还没有收藏的活动' : _err,
                      style:
                          const TextStyle(fontSize: 13, color: Colors.grey)),
                  if (_err.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: () => _load(reset: true),
                        child: const Text('重试')),
                  ],
                ]))
              : RefreshIndicator(
                  onRefresh: () => _load(reset: true),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.pixels > n.metrics.maxScrollExtent - 200) {
                        _load();
                      }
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
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))),
                          );
                        }
                        final a = _items[i];
                        return GestureDetector(
                          onLongPress: () => _remove(a),
                          child: ActivityCard(
                            a: a,
                            trailing: const Icon(Icons.chevron_right,
                                color: Colors.grey, size: 18),
                            onTap: () async {
                              final id = int.tryParse(
                                  (a['id'] ?? '').toString());
                              if (id == null) return;
                              await Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          ActivityDetailPage(id: id)));
                              _load(reset: true);
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ),
    );
  }
}

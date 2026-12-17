import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_appearance.dart';

/// 活动公告 — 官方 ActivityNoticesAct
/// 接口：POST apis/activity/news/list {activityId,page,limit}
/// 字段：title, content, createdAt, creater/realname, pics
class ActivityNoticePage extends StatefulWidget {
  const ActivityNoticePage({super.key, required this.activityId});
  final int activityId;

  @override
  State<ActivityNoticePage> createState() => _ActivityNoticePageState();
}

class _ActivityNoticePageState extends State<ActivityNoticePage> {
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
      final r = await Api.activityNoticeList(widget.activityId, page: _page);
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
    return Scaffold(
      appBar: AppBar(title: const Text('活动公告')),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.campaign_outlined,
                      size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text(_err.isEmpty ? '暂无公告' : _err,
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
                        final m = _items[i];
                        final title = (m['title'] ?? '').toString();
                        final content = (m['content'] ?? '').toString();
                        final who = (m['creater'] ?? m['realname'] ?? '')
                            .toString();
                        final time =
                            (m['createdAt'] ?? m['createdTime'] ?? '').toString();
                        final pics = ((m['pics'] as List?) ?? const [])
                            .whereType<Map>()
                            .map((e) => e.cast<String, dynamic>())
                            .toList();
                        return Card(
                          elevation: 0,
                          color: kSurface,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: Colors.grey.shade200)),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (title.isNotEmpty) ...[
                                    Text(title,
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 6),
                                  ],
                                  Text(content,
                                      style: const TextStyle(
                                          fontSize: 13.5, height: 1.65)),
                                  if (pics.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final p in pics)
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: Image.network(
                                                (p['url'] ?? p['name'] ?? '')
                                                    .toString(),
                                                width: 76,
                                                height: 76,
                                                fit: BoxFit.cover,
                                                errorBuilder: (c2, o, s) =>
                                                    Container(
                                                        width: 76,
                                                        height: 76,
                                                        color:
                                                            Colors.grey.shade200,
                                                        child: const Icon(
                                                            Icons.broken_image,
                                                            size: 18,
                                                            color:
                                                                Colors.grey))),
                                          ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(children: [
                                    if (who.isNotEmpty) ...[
                                      const Icon(Icons.person_outline,
                                          size: 12, color: Colors.grey),
                                      const SizedBox(width: 3),
                                      Text(who,
                                          style: const TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey)),
                                      const SizedBox(width: 10),
                                    ],
                                    if (time.isNotEmpty)
                                      Text(time,
                                          style: const TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey)),
                                  ]),
                                ]),
                          ),
                        );
                      },
                    ),
                  ),
                ),
    );
  }
}

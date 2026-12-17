import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity.dart';
import 'ui_activity_card.dart';
import 'ui_evaluate.dart';
import 'lib_appearance.dart';

/// 我的评价 — 官方 MyEvaluateAct：
///   「待评价」= apis/todo/evaluate（TodoActivityFrag, code=event3）
///   「已评价」= apis/activity/has-evaluate（CompleteEvaluateFrag）
class MyEvaluatePage extends StatefulWidget {
  const MyEvaluatePage({super.key});

  @override
  State<MyEvaluatePage> createState() => _MyEvaluatePageState();
}

class _MyEvaluatePageState extends State<MyEvaluatePage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    // TabBar 必须有 controller：要么自己建 TabController，要么套
    // DefaultTabController。这里只需要「点一下切内容」，用后者最省。
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('我的评价'),
          bottom: TabBar(
            onTap: (i) => setState(() => _tab = i),
            tabs: const [Tab(text: '待评价'), Tab(text: '已评价')],
          ),
        ),
        body: IndexedStack(
          index: _tab,
          children: const [_TodoEvaluateTab(), _DoneEvaluateTab()],
        ),
      ),
    );
  }
}

/// 待评价 —— 点「去评价」打开与官方一致的 AddEvaluateAct 表单
class _TodoEvaluateTab extends StatefulWidget {
  const _TodoEvaluateTab();

  @override
  State<_TodoEvaluateTab> createState() => _TodoEvaluateTabState();
}

class _TodoEvaluateTabState extends State<_TodoEvaluateTab>
    with AutomaticKeepAliveClientMixin {
  final List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _more = true;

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
    }
    if (!_more && !reset) return;
    setState(() => _loading = true);
    try {
      final r = await Api.evaluateTodo(page: _page);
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
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _evaluate(Map<String, dynamic> a) async {
    final id = int.tryParse((a['id'] ?? '').toString());
    if (id == null) return;
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => EvaluatePage(
              activityId: id,
              title: (a['name'] ?? '').toString(),
              cover: (a['logo'] ?? '').toString(),
            )));
    if (ok == true) _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty) {
      return const _Empty(icon: Icons.rate_review_outlined, text: '没有待评价的活动');
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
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
            onTap: () => _openDetail(a),
            footer: Row(children: [
              const Expanded(
                child: Text('活动已结束，快来评价吧',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ),
              SizedBox(
                height: 30,
                child: ElevatedButton(
                  onPressed: () => _evaluate(a),
                  style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: const TextStyle(fontSize: 12)),
                  child: const Text('去评价'),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }

  void _openDetail(Map<String, dynamic> a) {
    final id = int.tryParse((a['id'] ?? '').toString());
    if (id == null) return;
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ActivityDetailPage(id: id)));
  }
}

/// 已评价 —— 星级 + 内容 + 图片；canDelEdit==1 时可编辑/删除
class _DoneEvaluateTab extends StatefulWidget {
  const _DoneEvaluateTab();

  @override
  State<_DoneEvaluateTab> createState() => _DoneEvaluateTabState();
}

class _DoneEvaluateTabState extends State<_DoneEvaluateTab>
    with AutomaticKeepAliveClientMixin {
  final List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await Api.hasEvaluateList();
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll((r['list'] as List).cast<Map<String, dynamic>>());
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit(Map<String, dynamic> a) async {
    final id = int.tryParse((a['id'] ?? '').toString());
    if (id == null) return;
    final pics = ((a['pics'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => EvaluatePage(
              activityId: id,
              title: (a['name'] ?? '').toString(),
              cover: (a['logo'] ?? '').toString(),
              star: int.tryParse((a['star'] ?? 5).toString()) ?? 5,
              content: (a['content'] ?? '').toString(),
              pics: pics,
            )));
    if (ok == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> a) async {
    final eid = (a['evaluateId'] ?? '').toString();
    if (eid.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除评价'),
        content: const Text('删除后不可恢复，确定删除这条评价吗？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消')),
          ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('删除')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.deleteEvaluate(eid);
      if (!mounted) return;
      setState(() => _items.remove(a));
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('评价已删除')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty) {
      return const _Empty(icon: Icons.rate_review_outlined, text: '还没有评价过的活动');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _items.length,
        itemBuilder: (c, i) {
          final a = _items[i];
          final star = int.tryParse((a['star'] ?? 0).toString()) ?? 0;
          final content = (a['content'] ?? '').toString();
          final pics = ((a['pics'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
          final canEdit = (a['canDelEdit'] ?? 0).toString() == '1';
          return ActivityCard(
            a: a,
            onTap: () {
              final id = int.tryParse((a['id'] ?? '').toString());
              if (id == null) return;
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ActivityDetailPage(id: id)));
            },
            footer: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    for (var k = 1; k <= 5; k++)
                      Icon(k <= star ? Icons.star : Icons.star_border,
                          size: 15, color: Colors.amber.shade700),
                    const SizedBox(width: 8),
                    const Text('我的评价',
                        style: TextStyle(fontSize: 11, color: Colors.grey)),
                    const Spacer(),
                    if (canEdit) ...[
                      InkWell(
                          onTap: () => _edit(a),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Text('编辑',
                                style: TextStyle(
                                    fontSize: 12, color: kPrimary)),
                          )),
                      InkWell(
                          onTap: () => _delete(a),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Text('删除',
                                style:
                                    TextStyle(fontSize: 12, color: Colors.red)),
                          )),
                    ],
                  ]),
                  if (content.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(content,
                        style: const TextStyle(fontSize: 13, height: 1.5)),
                  ],
                  if (pics.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 64,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: pics.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (c2, k) {
                          final url =
                              (pics[k]['url'] ?? pics[k]['name'] ?? '')
                                  .toString();
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: url.isEmpty
                                ? Container(
                                    width: 64,
                                    height: 64,
                                    color: Colors.grey.shade200,
                                    child: const Icon(Icons.image,
                                        size: 18, color: Colors.grey))
                                : Image.network(url,
                                    width: 64,
                                    height: 64,
                                    fit: BoxFit.cover,
                                    errorBuilder: (c3, o, s) => Container(
                                        width: 64,
                                        height: 64,
                                        color: Colors.grey.shade200,
                                        child: const Icon(Icons.broken_image,
                                            size: 18, color: Colors.grey))),
                          );
                        },
                      ),
                    ),
                  ],
                ]),
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 48, color: Colors.grey.shade400),
        const SizedBox(height: 10),
        Text(text, style: const TextStyle(fontSize: 13, color: Colors.grey)),
      ]),
    );
  }
}

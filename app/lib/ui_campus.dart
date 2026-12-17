import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_post_detail.dart';
import 'ui_post_new.dart';
import 'lib_appearance.dart';

/// Campus life — 同校 / 全国 tabs, infinite scroll, FAB to publish.
class CampusLifePage extends StatefulWidget {
  const CampusLifePage({super.key});

  @override
  State<CampusLifePage> createState() => _CampusLifePageState();
}

class _CampusLifePageState extends State<CampusLifePage> {
  int _tab = 0; // 0 same school, 1 national
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
  // MUST start false: _load() returns early when _loading is true, so an
  // initial true value would deadlock the page on the spinner forever
  bool _loading = false;
  bool _hasMore = true;
  String? _err;
  int _gen = 0;
  ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >=
        _scroll.position.maxScrollExtent - 300) {
      _load();
    }
  }

  void _switchTab(int i) {
    if (_tab == i) return;
    _gen++;
    _scroll.dispose();
    final sc = ScrollController();
    sc.addListener(_onScroll);
    _scroll = sc;
    setState(() {
      _tab = i;
      _items = [];
      _page = 0;
      // do NOT set _loading here: _load() bails out while it is true
      _hasMore = true;
      _err = null;
    });
    _load();
  }

  Future<void> _load() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _err = null;
    });
    final gen = _gen;
    try {
      final page = _page + 1;
      final f = _tab == 0
          ? Api.schoolWeiboList(page: page, size: 10)
          : Api.nationalWeibo(page: page, size: 10);
      final list = await f;
      if (!mounted || gen != _gen) return;
      setState(() {
        _items = <Map<String, dynamic>>[..._items, ...list];
        _page = page;
        _hasMore = list.length >= 10;
        _loading = false;
      });
    } catch (e) {
      if (mounted && gen == _gen) {
        setState(() {
          _err = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _openPost(Map<String, dynamic> p) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PostDetailPage(weiboId: (p['weibo_id'] ?? '').toString())));
  }

  String _time(String c) {
    if (c.isEmpty) return '';
    try {
      final t = DateTime.tryParse(c)?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(int.parse(c) * 1000);
      final now = DateTime.now();
      if (t.isBefore(now)) {
        final d = now.difference(t);
        if (d.inDays > 0) return d.inDays.toString() + '天前';
        if (d.inHours > 0) return d.inHours.toString() + '小时前';
        if (d.inMinutes > 0) return d.inMinutes.toString() + '分钟前';
        return '刚刚';
      }
    } catch (_) {}
    return c;
  }

  Widget _item(Map<String, dynamic> p) {
    final uname = (p['uname'] ?? '').toString();
    final face = (p['face'] ?? '').toString();
    final content = (p['content'] ?? '').toString();
    final ctime = (p['ctime'] ?? '').toString();
    final imgs = (p['images'] as List?) ?? const [];
    final heart = (p['heart'] ?? '0').toString();
    final comment = (p['comment'] ?? '0').toString();
    final schoolname = (p['schoolname'] ?? '').toString();
    final themes = p['themes'];
    final themeName = themes is Map ? (themes['name'] ?? '').toString() : '';
    final imgsL = imgs
        .where((e) => e is Map)
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();

    return Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        elevation: 1,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12), side: BorderSide.none),
        child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openPost(p),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        CircleAvatar(
                            radius: 18,
                            backgroundColor: Colors.blueGrey.shade100,
                            child: face.isNotEmpty
                                ? ClipOval(child: Image.network(face,
                                    width: 36, height: 36, fit: BoxFit.cover,
                                    errorBuilder: (c, o, s) => const Icon(Icons.person,
                                        size: 18, color: Colors.blueGrey)))
                                : const Icon(Icons.person, size: 18,
                                    color: Colors.blueGrey)),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(uname,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                              if (schoolname.isNotEmpty && _tab == 1)
                                Text(schoolname,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey)),
                            ])),
                        Text(_time(ctime),
                            style: const TextStyle(
                                fontSize: 11, color: Colors.grey)),
                      ]),
                      const SizedBox(height: 10),
                      Text(content,
                          style: const TextStyle(fontSize: 14, height: 1.4)),
                      if (themeName.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text('#' + themeName,
                                style: TextStyle(
                                    fontSize: 12, color: kPrimary))),
                      if (imgsL.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        GridView.count(
                            crossAxisCount: 3,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 4,
                            crossAxisSpacing: 4,
                            childAspectRatio: 1,
                            children: [
                              for (final im in imgsL)
                                ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Image.network(
                                        (im['thumbmiddleurl'] ?? im['picurl'] ?? '')
                                            .toString(),
                                        fit: BoxFit.cover,
                                        errorBuilder: (c, o, s) =>
                                            Container(color: Colors.grey.shade200))),
                            ]),
                      ],
                      const SizedBox(height: 10),
                      Row(children: [
                        Icon(Icons.favorite_border, size: 14, color: Colors.grey.shade500),
                        const SizedBox(width: 4),
                        Text(heart, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        const SizedBox(width: 16),
                        Icon(Icons.chat_bubble_outline, size: 14, color: Colors.grey.shade500),
                        const SizedBox(width: 4),
                        Text(comment, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      ]),
                    ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        body: SafeArea(
            child: Column(children: [
          // tab bar
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(10)),
                  child: Row(children: [
                    for (var i = 0; i < 2; i++) ...[
                      Expanded(
                          child: GestureDetector(
                              onTap: () => _switchTab(i),
                              child: Container(
                                  height: 34,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      color: _tab == i
                                          ? Colors.white
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: _tab == i
                                          ? const [
                                              BoxShadow(color: Colors.black12,
                                                  blurRadius: 2)
                                            ]
                                          : null),
                                  child: Text(i == 0 ? '同校' : '全国',
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: _tab == i
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: _tab == i
                                              ? kPrimary
                                              : Colors.grey))))),
                    ]]),
                  )),
          Expanded(
              child: _loading && _items.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _err != null && _items.isEmpty
                      ? Center(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.cloud_off,
                                    size: 40, color: Colors.red.shade300),
                                const SizedBox(height: 10),
                                Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 30),
                                    child: Text(_err!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            color: Colors.red,
                                            fontSize: 12))),
                                const SizedBox(height: 14),
                                OutlinedButton.icon(
                                    onPressed: () {
                                      _gen++;
                                      _hasMore = true;
                                      _load();
                                    },
                                    icon: const Icon(Icons.refresh, size: 16),
                                    label: const Text('点击重试')),
                              ]))
                      : RefreshIndicator(
                          onRefresh: () async {
                            _gen++;
                            setState(() {
                              _items = [];
                              _page = 0;
                              _hasMore = true;
                            });
                            _load();
                          },
                          child: ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.only(bottom: 80),
                              itemCount: _items.length + (_hasMore ? 1 : 0),
                              itemBuilder: (c, i) {
                                if (i >= _items.length) {
                                  return Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Center(
                                          child: Text(
                                              _loading
                                                  ? '加载中...'
                                                  : '没有更多了',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey))));
                                }
                                return _item(_items[i]);
                              }))),
        ])),
        floatingActionButton: FloatingActionButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const PostNewPage())),
            child: const Icon(Icons.edit_note)));
  }
}

import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_web.dart';
import 'ui_activity.dart';

/// 活动案例 — official /activity/#/event parity (native).
/// Top banner = /api/article/best (legacy oauth pair, best-effort);
/// list = LUT POST apis/activity/grade (order 0=热门, 1=最新),
/// the same endpoint the official H5 NewListRank uses.
class NationEventPage extends StatefulWidget {
  const NationEventPage({super.key});

  @override
  State<NationEventPage> createState() => _NationEventPageState();
}

class _NationEventPageState extends State<NationEventPage> {
  List<Map<String, dynamic>> _banners = [];
  List<Map<String, dynamic>> _events = [];
  bool _loading = true;
  bool _loadingMore = false;
  String? _err;
  String _bannerErr = '';
  final PageController _pager = PageController();
  final ScrollController _scroll = ScrollController();
  int _banner = 0;
  int _order = 0; // 0 热门, 1 最新
  int _page = 1;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _pager.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >=
            _scroll.position.maxScrollExtent - 300 &&
        !_loadingMore &&
        _hasMore) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
      _hasMore = true;
    });
    try {
      final e = await Api.caseGradeList(page: 1, limit: 10, order: _order);
      final banners = await _safeBanners();
      if (!mounted) return;
      setState(() {
        _banners = banners;
        _events = e['list'] as List<Map<String, dynamic>>;
        final total = ((e['pageInfo'] as Map?)?['total'] ?? 0).toString();
        _hasMore = _events.length < (int.tryParse(total) ?? 0);
        _page = 1;
        _loading = false;
        if (banners.isEmpty) _bannerErr = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = '$e';
      });
    }
  }

  List<Map<String, dynamic>> _bannersFromCache = const [];

  Future<List<Map<String, dynamic>>> _safeBanners() async {
    try {
      final b = await Api.bestArticleBanners();
      _bannersFromCache = b;
      return b;
    } catch (_) {
      return _bannersFromCache;
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = _page + 1;
      final e = await Api.caseGradeList(page: page, limit: 10, order: _order);
      if (!mounted) return;
      final list = e['list'] as List<Map<String, dynamic>>;
      final total = ((e['pageInfo'] as Map?)?['total'] ?? 0).toString();
      setState(() {
        _events = [..._events, ...list];
        _page = page;
        _hasMore = _events.length < (int.tryParse(total) ?? 0);
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _switchOrder(int o) {
    if (o == _order) return;
    setState(() => _order = o);
    _load();
  }

  String _big(String url) {
    if (url.isEmpty) return url;
    return url.replaceFirst(RegExp(r'imageView2/[^ ]*'), 'imageView2/0/w/750/h/420');
  }

  String _cover(String url) {
    if (url.isEmpty) return url;
    final clean = url.split('?').first;
    if (clean.contains('imageView2/')) {
      return url.replaceFirst(RegExp(r'imageView2/[^?]*'), 'imageView2/0/w/400/h/300');
    }
    return url;
  }

  Widget _bannerView() {
    if (_banners.isEmpty) return const SizedBox.shrink();
    return SizedBox(
        height: 170,
        child: Stack(children: [
          PageView.builder(
              controller: _pager,
              itemCount: _banners.length,
              onPageChanged: (i) => setState(() => _banner = i),
              itemBuilder: (c, i) {
                final b = _banners[i];
                final cover = _big((b['cover'] ?? b['pic'] ?? '').toString());
                final title = (b['title'] ?? '').toString();
                return InkWell(
                    onTap: () {
                      final u = (b['url'] ?? b['link'] ?? b['content_url'] ?? '').toString();
                      if (u.isNotEmpty) PuWeb.open(u, title);
                    },
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: cover.isEmpty
                                ? Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.image, size: 40, color: Colors.blueGrey))
                                : Image.network(cover, fit: BoxFit.cover,
                                    errorBuilder: (c2, o, s) => Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.image, size: 40, color: Colors.blueGrey))))));
              }),
          Positioned(
              left: 12, right: 12, bottom: 8,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < _banners.length; i++)
                  AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: i == _banner ? 16 : 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                          color: i == _banner ? Colors.white : Colors.white54,
                          borderRadius: BorderRadius.circular(3)))
              ])),
          if (_banners[_banner]['title'] != null && (_banners[_banner]['title'] ?? '').toString().isNotEmpty)
            Positioned(
                left: 12, right: 12, bottom: 20,
                child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.black.withOpacity(.45), borderRadius: BorderRadius.circular(6)),
                    child: Text((_banners[_banner]['title'] ?? '').toString(),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 12)))),
        ]));
  }

  Widget _tabs() {
    Widget tab(String label, int o) {
      final on = _order == o;
      return GestureDetector(
          onTap: () => _switchOrder(o),
          child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                  color: on ? Colors.blue : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(16)),
              child: Text(label,
                  style: TextStyle(fontSize: 12, color: on ? Colors.white : Colors.grey.shade700, fontWeight: on ? FontWeight.w600 : FontWeight.normal))));
    }
    return Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: Row(children: [
          tab('热门案例', 0),
          const SizedBox(width: 8),
          tab('最新案例', 1),
        ]));
  }

  Widget _eventCard(Map<String, dynamic> e) {
    final id = e['id']?.toString() ?? '';
    final name = (e['name'] ?? e['title'] ?? '').toString();
    final cover = (e['url'] ?? e['cover'] ?? e['logo'] ?? '').toString();
    final school = (e['schoolName'] ?? e['schoolname'] ?? '').toString();
    final joins = (e['joinUserCount'] ?? '').toString();
    final startT = (e['startTime'] ?? '').toString();
    final endT = (e['endTime'] ?? '').toString();
    final period = (startT.isNotEmpty || endT.isNotEmpty)
        ? (startT.isEmpty ? '' : startT.substring(5, 10)) + ' ~ ' + (endT.isEmpty ? '' : endT.substring(5, 10))
        : '';
    return Card(
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        color: Colors.grey.shade50,
        child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              final idI = int.tryParse(id);
              if (idI == null) return;
              // official restriction: only own-school events can be viewed
              final sid = int.tryParse((e['sid'] ?? '').toString());
              final my = int.tryParse(Api.s.schoolGoId);
              if (sid != null && my != null && sid != my) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('该案例属于其他学校，官方暂不支持查看详情')));
                return;
              }
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ActivityDetailPage(id: idI)));
            },
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  cover.isEmpty
                      ? ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 84, height: 60, child: Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.event, color: Colors.blueGrey))))
                      : ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 84, height: 60, child: Image.network(_cover(cover), fit: BoxFit.cover, errorBuilder: (c, o, s) => Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.event, color: Colors.blueGrey))))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Row(children: [
                      if (school.isNotEmpty)
                        Flexible(child: Text(school, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Colors.grey.shade700))),
                      const Spacer(),
                      if (period.isNotEmpty) Text(period, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      Icon(Icons.people_outline, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 3),
                      Text('参与 $joins', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                    ]),
                  ])),
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(title: const Text('活动案例')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _err != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_err!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red, fontSize: 12)),
                    const SizedBox(height: 10),
                    ElevatedButton(onPressed: _load, child: const Text('重试')),
                  ])))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          _bannerView(),
                          _tabs(),
                          if (_events.isEmpty)
                            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('暂无案例', style: TextStyle(color: Colors.grey))))
                          else ...[
                            for (final e in _events) _eventCard(e),
                            if (_loadingMore)
                              const Padding(padding: EdgeInsets.all(14), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))))
                            else if (!_hasMore)
                              Padding(padding: const EdgeInsets.all(14), child: Center(child: Text('没有更多了', style: TextStyle(fontSize: 11, color: Colors.grey.shade400)))),
                          ],
                        ])));
  }
}


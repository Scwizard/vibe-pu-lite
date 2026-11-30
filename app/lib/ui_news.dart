import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_web.dart';

/// 青年资讯 — official HeadLinesActivity parity (native feed).
/// POST pocketuni.net/api/article/spiderArticleList (legacy oauth pair),
/// items open their h5.pocketuni.net article page in the webview.
class YouthNewsPage extends StatefulWidget {
  const YouthNewsPage({super.key});

  @override
  State<YouthNewsPage> createState() => _YouthNewsPageState();
}

class _YouthNewsPageState extends State<YouthNewsPage> {
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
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
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) _loadMore();
  }

  Future<void> _load() async {
    if (_loading) return;
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _page = 0;
      _items = [];
      _hasMore = true;
      _err = null;
    });
    _page++;
    try {
      final list = await Api.youthNews(page: _page, count: 10);
      if (gen != _gen) return;
      setState(() {
        _items = list;
        _hasMore = list.length >= 10;
        if (list.isEmpty && _err == null) _err = '暂无资讯（需要登录且旧版授权有效）';
      });
    } catch (e) {
      if (gen != _gen) return;
      setState(() {
        _err = '$e';
        _hasMore = false;
      });
    }
    if (gen == _gen && mounted) setState(() => _loading = false);
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    final gen = _gen;
    _loading = true;
    _page++;
    try {
      final list = await Api.youthNews(page: _page, count: 10);
      if (gen != _gen) return;
      if (mounted) {
        setState(() {
          _items = _items..addAll(list);
          _hasMore = list.length >= 10;
        });
      }
    } catch (_) {
      _hasMore = false;
    }
    if (gen == _gen && mounted) setState(() => _loading = false);
  }

  String _bigCover(String url) {
    if (url.isEmpty) return url;
    return url.replaceFirst(RegExp(r'imageView2/[^ ]*'), 'imageView2/0/w/750/h/422');
  }

  String _fmtTime(String epoch) {
    final s = int.tryParse(epoch) ?? 0;
    if (s == 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(s * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  String _num(String v) {
    final n = int.tryParse(v) ?? 0;
    if (n >= 10000) return (n / 10000).toStringAsFixed(1) + 'w';
    if (n >= 1000) return (n / 1000).toStringAsFixed(1) + 'k';
    return '$n';
  }

  Widget _card(Map<String, dynamic> a) {
    final title = (a['title'] ?? '').toString();
    final cover = _bigCover((a['cover'] ?? '').toString());
    final url = (a['content_url'] ?? '').toString();
    final author = (a['author'] ?? '').toString();
    final clicks = (a['click_number'] ?? '').toString();
    final ups = (a['up_number'] ?? '').toString();
    final time = _fmtTime((a['timeline'] ?? a['publish_time'] ?? '').toString());
    final tag = (a['tag_name'] ?? '').toString();
    return Card(
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: url.isEmpty ? null : () => PuWeb.open(url, title),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              cover.isEmpty
                  ? Container(height: 120, color: Colors.blueGrey.shade100, child: const Icon(Icons.article, size: 40, color: Colors.blueGrey))
                  : SizedBox(
                      height: 178,
                      width: double.infinity,
                      child: Image.network(cover, fit: BoxFit.cover,
                          errorBuilder: (c, o, s) => Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.article, size: 40, color: Colors.blueGrey)))),
              Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (tag.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.orange.withOpacity(.12), borderRadius: BorderRadius.circular(4)),
                              child: Text(tag, style: TextStyle(fontSize: 10, color: Colors.orange.shade800)))),
                    Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.35)),
                    const SizedBox(height: 8),
                    Row(children: [
                      if (author.isNotEmpty) Text(author, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                      const SizedBox(width: 12),
                      Icon(Icons.remove_red_eye_outlined, size: 12, color: Colors.grey.shade500),
                      const SizedBox(width: 2),
                      Text(_num(clicks), style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                      const SizedBox(width: 12),
                      Icon(Icons.thumb_up_outlined, size: 12, color: Colors.grey.shade500),
                      const SizedBox(width: 2),
                      Text(_num(ups), style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                      const Spacer(),
                      if (time.isNotEmpty) Text(time, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    ]),
                  ])),
            ])));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(title: const Text('青年资讯')),
        body: _err != null && _items.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_err!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red))))
            : _items.isEmpty && _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _items.length + (_hasMore ? 1 : 0),
                        itemBuilder: (c, i) {
                          if (i >= _items.length) {
                            return const Padding(padding: EdgeInsets.all(16), child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))));
                          }
                          return _card(_items[i]);
                        })));
  }
}

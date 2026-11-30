import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_tribe_detail.dart';

/// 二课部落 — official FindTribeAct/FindTribeFrag parity.
/// POST apis.pocketuni.net/apis/tribe/list {page, limit, title?}
/// Card: logo, name, category/type chips, college, activity vigour.
class FindTribePage extends StatefulWidget {
  const FindTribePage({super.key});

  @override
  State<FindTribePage> createState() => _FindTribePageState();
}

class _FindTribePageState extends State<FindTribePage> {
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _err;
  String _title = '';
  int _gen = 0;
  final TextEditingController _search = TextEditingController();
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
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) _loadMore();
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
    while (_hasMore && gen == _gen) {
      _page++;
      try {
        final r = await Api.tribeList(
            page: _page, limit: 20, title: _title.trim());
        if (gen != _gen) return;
        final list = ((r['list'] as List?) ?? const [])
            .where((e) => e is Map)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        setState(() => _items = _items..addAll(list));
        final info = (r['pageInfo'] as Map?) ?? const {};
        final total = info['total'] == null ? 0 : (info['total'] as num).toInt();
        _hasMore = _items.length < (total > 0 ? total : _page * 20) && list.length >= 20;
      } catch (e) {
        if (gen != _gen) return;
        if (_items.isEmpty) setState(() => _err = '$e');
        _hasMore = false;
      }
      if (gen != _gen) return;
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    _loading = true;
    final gen = _gen;
    _page++;
    try {
      final r = await Api.tribeList(
          page: _page, limit: 20, title: _title.trim());
      if (gen != _gen) return;
      final list = ((r['list'] as List?) ?? const [])
          .where((e) => e is Map)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final info = (r['pageInfo'] as Map?) ?? const {};
      final total = info['total'] == null ? 0 : (info['total'] as num).toInt();
      if (mounted) {
        setState(() {
          _items = _items..addAll(list);
          _hasMore = list.length >= 20 && (total == 0 || _items.length < total);
        });
      }
    } catch (_) {
      _hasMore = false;
    }
    if (gen == _gen && mounted) setState(() => _loading = false);
  }

  void _openDetail(Map<String, dynamic> t) {
    final id = int.tryParse((t['id'] ?? '').toString());
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute(

        builder: (_) => TribeDetailPage(id: id)));
  }

  Widget _chip(String text, Color color) {
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(4)),
        child: Text(text, style: TextStyle(fontSize: 10, color: color)));
  }

  Widget _card(Map<String, dynamic> t) {
    final name = (t['name'] ?? '').toString();
    final logo = (t['logo'] ?? '').toString();
    final typeName = (t['typeName'] ?? '').toString();
    final cat = (t['categoryId'] ?? '').toString();
    final college = (t['college'] ?? '').toString();
    final active = t['activeNum'] == null ? '' : t['activeNum'].toString();
    return Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        elevation: 0,
        color: Colors.grey.shade50,
        child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openDetail(t),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  logo.isEmpty
                      ? ClipRRect(borderRadius: BorderRadius.circular(8),
                          child: SizedBox(width: 56, height: 56, child: Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.groups))))
                      : ClipRRect(borderRadius: BorderRadius.circular(8),
                          child: SizedBox(width: 56, height: 56, child: Image.network(logo, fit: BoxFit.cover,
                              errorBuilder: (c, o, s) => Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.groups))))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      if (typeName.isNotEmpty) _chip(typeName, Colors.blue),
                      if (cat.isNotEmpty) _chip(cat, Colors.teal),
                      if (college.isNotEmpty) _chip(college, Colors.indigo),
                    ]),
                  ])),
                  if (active.isNotEmpty)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.local_fire_department, size: 14, color: Colors.deepOrange.shade700),
                      const SizedBox(width: 2),
                      Text(active, style: TextStyle(fontSize: 11, color: Colors.deepOrange.shade700)),
                    ]),
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            title: const Text('二课部落'),
            bottom: PreferredSize(
                preferredSize: const Size.fromHeight(52),
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: TextField(
                        controller: _search,
                        decoration: InputDecoration(
                            isDense: true,
                            prefixIcon: const Icon(Icons.search, size: 20),
                            hintText: '搜索部落名称',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                            filled: true,
                            fillColor: Colors.grey.shade200),
                        onSubmitted: (v) {
                          _title = v;
                          _load();
                        })))),
        body: Column(children: [
          Expanded(child: _err != null && _items.isEmpty
              ? Center(child: Text(_err!, style: const TextStyle(color: Colors.red)))
              : _items.isEmpty && _loading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: _items.length + (hasMore2() ? 1 : 0),
                          itemBuilder: (c, i) {
                            if (i >= _items.length) return const Padding(padding: EdgeInsets.all(16), child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))));
                            return _card(_items[i]);
                          })))]
        ));
  }

  bool hasMore2() => _hasMore;
}

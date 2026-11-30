import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_web.dart';

/// 问卷调查 — official applyNew /questionnaire parity (native list).
/// POST apis/survey/list {page, limit}; item -> official web form.
class SurveyPage extends StatefulWidget {
  const SurveyPage({super.key});

  @override
  State<SurveyPage> createState() => _SurveyPageState();
}

class _SurveyPageState extends State<SurveyPage> {
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _err;
  String _emptyHint = '';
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
      _emptyHint = '';
    });
    _page++;
    try {
      final r = await Api.surveyList(page: _page, limit: 10);
      if (gen != _gen) return;
      final list = _asMaps(r);
      final info = (r['pageInfo'] as Map?) ?? const {};
      final total = info['total'] == null ? 0 : (info['total'] as num).toInt();
      setState(() {
        _items = list;
        _hasMore = list.length >= 10 && (total == 0 || _items.length < total);
        // API succeeded (token valid) but the school has no published surveys:
        // show a neutral hint, NOT a login requirement.
        if (list.isEmpty) {
          _emptyHint = '暂无可填写的问卷\n（学校未发布问卷时列表为空，登录状态正常）';
        }
      });
    } catch (e) {
      if (gen != _gen) return;
      final msg = e.toString();
      final auth = msg.contains('401') || msg.contains('Please Login') || msg.contains('授权');
      setState(() {
        _err = auth ? msg + '\n\n（授权可能失效，请重新登录后重试）' : msg;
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
      final r = await Api.surveyList(page: _page, limit: 10);
      if (gen != _gen) return;
      final list = _asMaps(r);
      final info = (r['pageInfo'] as Map?) ?? const {};
      final total = info['total'] == null ? 0 : (info['total'] as num).toInt();
      if (mounted) {
        setState(() {
          _items = _items..addAll(list);
          _hasMore = list.length >= 10 && (total == 0 || _items.length < total);
        });
      }
    } catch (_) {
      _hasMore = false;
    }
    if (gen == _gen && mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> _asMaps(Map<String, dynamic> r) {
    final raw = (r['list'] as List?) ?? const [];
    return raw.where((e) => e is Map)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  String _time(Map<String, dynamic> s) {
    for (final k in ['ctime', 'createTime', 'start_time', 'startTime', 'time']) {
      final v = s[k];
      if (v == null) continue;
      final t = v.toString();
      final sec = int.tryParse(t);
      if (sec != null && sec > 1000000000) {
        final d = DateTime.fromMillisecondsSinceEpoch(sec * 1000);
        String two(int n) => n.toString().padLeft(2, '0');
        return '${d.year}-${two(d.month)}-${two(d.day)}';
      }
      if (t.length >= 10) return t.substring(0, 10);
    }
    return '';
  }

  Widget _card(Map<String, dynamic> s) {
    final id = s['id']?.toString() ?? '';
    final title = (s['title'] ?? s['name'] ?? '').toString();
    final sub = (s['subtitle'] ?? s['desc'] ?? s['description'] ?? '').toString();
    final time = _time(s);
    return Card(
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        color: Colors.grey.shade50,
        child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => PuWeb.open('https://mobile.pocketuni.net/applyNew/#/questionnaire/form?id=$id', title.isNotEmpty ? title : '问卷'),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(color: Colors.teal.withOpacity(.12), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.question_answer, color: Colors.teal)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title.isNotEmpty ? title : '问卷$id', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                    if (time.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(time, style: TextStyle(fontSize: 11, color: Colors.grey.shade600))),
                  ])),
                  Icon(Icons.chevron_right, color: Colors.grey.shade400),
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(title: const Text('问卷调查')),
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

import 'package:flutter/material.dart';

import 'lib_api.dart';

/// 学分认定 — official applyNew /search parity (native tree view).
/// GET apis/apply/list -> category tree with form items; tap a category to
/// expand its sub-categories / form fields (application submission stays on
/// the official web form, same as the official app's deep flows).
class ApplyPage extends StatefulWidget {
  const ApplyPage({super.key});

  @override
  State<ApplyPage> createState() => _ApplyPageState();
}

class _ApplyPageState extends State<ApplyPage> {
  List<Map<String, dynamic>> _cats = [];
  bool _loading = true;
  String? _err;
  final Set<int> _open = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final list = await Api.applyCategoryList();
      if (!mounted) return;
      setState(() {
        _cats = list;
        _loading = false;
        if (list.isEmpty) _err = '未获取到认定分类（需登录）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = '$e';
      });
    }
  }

  bool _isOpen(dynamic id) => _open.contains(int.tryParse(id.toString()) ?? -1);

  void _toggle(dynamic id) {
    final v = int.tryParse(id.toString()) ?? -1;
    setState(() {
      if (!_open.remove(v)) _open.add(v);
    });
  }

  Widget _formChip(String name) {
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Colors.blue.withOpacity(.1), borderRadius: BorderRadius.circular(4)),
        child: Text(name, style: TextStyle(fontSize: 11, color: Colors.blue.shade800)));
  }

  Widget _catCard(Map<String, dynamic> c, int depth) {
    final id = c['id']?.toString() ?? '';
    final name = (c['name'] ?? '').toString();
    final children = (c['children'] as List?) ?? const [];
    final forms = (c['formList'] as List?) ?? const [];
    final hasKids = children.isNotEmpty;
    final open = _isOpen(id);
    return Card(
        margin: EdgeInsets.only(left: 8.0 + depth * 16, right: 8, top: 6, bottom: 6),
        elevation: 0,
        color: Colors.grey.shade50,
        child: Column(children: [
          InkWell(
              onTap: () => _toggle(id),
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    if (hasKids)
                      Icon(open ? Icons.expand_more : Icons.chevron_right, size: 20, color: Colors.grey.shade600)
                    else
                      const Icon(Icons.check_circle_outline, size: 18, color: Colors.teal),
                    const SizedBox(width: 8),
                    Expanded(child: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    if (forms.isNotEmpty) Text('${forms.length} 项', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                  ]))),
          if (open && hasKids)
            for (final k in children)
              if (k is Map) _catCard(Map<String, dynamic>.from(k), depth + 1),
          if ((open || !hasKids) && forms.isNotEmpty)
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final f in forms)
                    if (f is Map) _formChip((f['name'] ?? '').toString())
                ])),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(title: const Text('学分认定'), actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loading ? null : _load),
        ]),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _err != null && _cats.isEmpty
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_err!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red))))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          for (final c in _cats) _catCard(c, 0)
                        ])));
  }
}

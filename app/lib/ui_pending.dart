import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity.dart';

/// Pending activity lists — 待签到 / 待签退 / 待评价. Official source is the
/// LUT todo endpoints (apis/todo/{signInTodo,signOutTodo,evaluate}) which
/// return LUT activities (name/logo/startTime/endTime/address/...); tapping
/// opens the LUT activity detail.
class PendingListPage extends StatefulWidget {
  /// can_sign_in | can_sign_out | can_evaluate
  final String type;
  final String title;
  const PendingListPage({super.key, required this.type, required this.title});

  @override
  State<PendingListPage> createState() => _PendingListPageState();
}

class _PendingListPageState extends State<PendingListPage> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  String? _err;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final list = await Api.pendingEvents(widget.type);
      if (!mounted || gen != _gen) return;
      setState(() {
        _items = list;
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

  // LUT timestamps arrive as "yyyy-MM-dd HH:mm:ss" strings
  String _short(dynamic v) {
    final s = v.toString().trim();
    if (s.length < 16) return s;
    return s.substring(5, 16); // "MM-dd HH:mm"
  }

  String _span(dynamic a, dynamic b) {
    final x = _short(a);
    final y = _short(b);
    if (x.isEmpty && y.isEmpty) return '';
    return x.isEmpty ? y : (y.isEmpty ? x : '$x — $y');
  }

  void _open(Map<String, dynamic> e) {
    final id = int.tryParse((e['id'] ?? '').toString());
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ActivityDetailPage(id: id)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cloud_off,
                            size: 40, color: Colors.red.shade300),
                        const SizedBox(height: 10),
                        Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 30),
                            child: Text(_err!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: Colors.red, fontSize: 12))),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('点击重试')),
                      ]))
              : _items.isEmpty
                  ? const Center(
                      child: Text('暂无待办活动',
                          style: TextStyle(color: Colors.grey, fontSize: 13)))
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        for (final e in _items)
                          Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              elevation: 1,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide.none),
                              child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => _open(e),
                                  child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Row(children: [
                                        ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: SizedBox(
                                                width: 72,
                                                height: 72,
                                                child: Image.network(
                                                    (e['logo'] ?? '')
                                                        .toString(),
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (c, o, s) =>
                                                        Container(
                                                            color: Colors
                                                                .blueGrey
                                                                .shade100,
                                                            child:
                                                                const Icon(
                                                                    Icons.event,
                                                                    size: 26,
                                                                    color: Colors.grey))))),
                                        const SizedBox(width: 10),
                                        Expanded(
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment
                                                        .start,
                                                children: [
                                                  Text(
                                                      (e['name'] ?? '')
                                                          .toString(),
                                                      maxLines: 2,
                                                      overflow: TextOverflow
                                                          .ellipsis,
                                                      style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight
                                                                  .w600)),
                                                  const SizedBox(height: 4),
                                                   _line(Icons.schedule, '活动时间',
                                                       _span(e['startTime'], e['endTime'])),
                                                   _line(Icons.location_on, '活动地点',
                                                       (e['address'] ?? '').toString()),
                                                   _line(Icons.event_available, '报名时间',
                                                       _span(e['joinStartTime'], e['joinEndTime'])),
                                                ])),
                                      ])))),
                      ]),
    );
  }

  Widget _line(IconData icon, String label, String value) {
    if (value.trim().isEmpty || value == ' — ') return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          Icon(icon, size: 12, color: Colors.grey),
          const SizedBox(width: 4),
          Text(label + ' ',
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Expanded(
              child: Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11))),
        ]));
  }
}

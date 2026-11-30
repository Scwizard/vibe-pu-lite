import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity.dart';

/// 活动日历 — official ActivityCalendarLutAct parity (simplified):
/// month grid with event dots + All/My tabs; day list from
/// apis/activity/list {startTime, endTime, my}; event -> ActivityDetailPage.
class ActivityCalendarPage extends StatefulWidget {
  const ActivityCalendarPage({super.key});

  @override
  State<ActivityCalendarPage> createState() => _ActivityCalendarPageState();
}

class _ActivityCalendarPageState extends State<ActivityCalendarPage> {
  late DateTime _month; // first of month
  late DateTime _sel;
  int _tab = 0; // 0 all, 1 mine (official entry opens on 全部)
  List<Map<String, dynamic>> _events = [];
  bool _loading = false;
  String? _err;
  int _gen = 0;

  static const _wk = ['日', '一', '二', '三', '四', '五', '六'];

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _month = DateTime(n.year, n.month, 1);
    _sel = n;
    _load();
  }

  int _epoch(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final last = DateTime(_month.year, _month.month + 1, 0);
      final r = await Api.activityList(
          page: 1,
          limit: 100,
          filters: {
            'startTime': _epoch(DateTime(_month.year, _month.month, 1)),
            'endTime': _epoch(DateTime(last.year, last.month, last.day, 23, 59, 59)),
            'my': _tab,
          });
      if (gen != _gen) return;
      var l = ((r['list'] as List?) ?? const [])
          .where((e) => e is Map)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      // 我的 tab: merge 报名待审核 (official MyActivityAct tab type=5,
      // apis/activity/myList/new) so pending joins count as my activities.
      if (_tab == 1) {
        try {
          final p = await Api.myActivityList(type: 5);
          if (gen != _gen) return;
          final have = l.map((e) => (e['id'] ?? '').toString()).toSet();
          for (final e in p['list'] as List<Map<String, dynamic>>) {
            if (!have.contains((e['id'] ?? '').toString())) {
              e['auditPending'] = true;
              l = [...l, e];
            }
          }
        } catch (_) {}
        // 待评价 (official home todo: apis/todo/evaluate) -> flag cards.
        try {
          final ev = await Api.evaluateTodo();
          if (gen != _gen) return;
          final todoIds = (ev['list'] as List<Map<String, dynamic>>)
              .map((e) => (e['id'] ?? '').toString())
              .toSet();
          l = l.map((e) {
                if (todoIds.contains((e['id'] ?? '').toString())) {
                  e['evalPending'] = true;
                }
                return e;
              }).toList();
        } catch (_) {}
      }
      setState(() => _events = l);
    } catch (e) {
      if (gen != _gen) return;
      setState(() {
        _events = [];
        _err = '$e';
      });
    }
    if (gen == _gen && mounted) setState(() => _loading = false);
  }

  void _shift(int dm) {
    _month = DateTime(_month.year, _month.month + dm, 1);
    _load();
  }

  Set<DateTime> _eventDays() {
    final s = <DateTime>{};
    for (final e in _events) {
      final st = (e['startTime'] ?? '').toString();
      if (st.length >= 10) {
        try {
          s.add(DateTime(int.parse(st.substring(0, 4)), int.parse(st.substring(5, 7)), int.parse(st.substring(8, 10))));
        } catch (_) {}
      }
    }
    return s;
  }

  List<Map<String, dynamic>> _dayEvents(DateTime d) {
    final key = d.year.toString().padLeft(4, '0') +
        '-' + d.month.toString().padLeft(2, '0') +
        '-' + d.day.toString().padLeft(2, '0');
    return _events.where((e) => (e['startTime'] ?? '').toString().startsWith(key)).toList();
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final days = _eventDays();
    final first = _month;
    final lead = first.weekday % 7; // Sunday-first
    final nDays = DateTime(_month.year, _month.month + 1, 0).day;
    final today = DateTime.now();
    final dayEvents = _dayEvents(_sel);

    final grid = <Widget>[for (var i = 0; i < lead; i++) const SizedBox.shrink()];
    for (var d = 1; d <= nDays; d++) {
      final dt = DateTime(_month.year, _month.month, d);
      final has = days.contains(dt);
      final isSel = _sameDay(dt, _sel);
      final isToday = _sameDay(dt, today);
      grid.add(GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() => _sel = dt);
          },
          child: Container(
              margin: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                  color: isSel ? Theme.of(context).colorScheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(8)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text('$d', style: TextStyle(
                        fontSize: 14,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
                        color: isSel ? Colors.white : (isToday ? Theme.of(context).colorScheme.primary : null)))),
                SizedBox(width: 4, height: 4, child: DecoratedBox(decoration: BoxDecoration(color: has ? Colors.orange : Colors.transparent, shape: BoxShape.circle))),
              ]))));
    }

    return Scaffold(
        appBar: AppBar(
            title: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
              Text('${_month.year}年${_month.month}月', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
            ]),
            actions: [
              TextButton(onPressed: () => setState(() => _sel = today), child: const Text('今天')),
            ]),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [
                for (var w = 0; w < 7; w++)
                  Expanded(child: Center(child: Text(_wk[w], style: TextStyle(fontSize: 12, color: Colors.grey.shade600)))),
              ])),
          GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.05,
              children: grid),
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(children: [
                _tabBtn(0, '全部活动'),
                const SizedBox(width: 8),
                _tabBtn(1, '我的活动'),
              ])),
          Expanded(child: _err != null && _events.isEmpty
              ? Center(child: Text(_err!, style: const TextStyle(color: Colors.red)))
              : _loading
                  ? const Center(child: CircularProgressIndicator())
                  : dayEvents.isEmpty
                      ? Center(child: Text('当天没有活动', style: TextStyle(color: Colors.grey.shade600)))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: dayEvents.length,
                          itemBuilder: (c, i) {
                            final e = dayEvents[i];
                            final name = (e['name'] ?? '').toString();
                            final st = (e['startTime'] ?? '').toString();
                            final status = (e['statusName'] ?? '').toString();
                            final join = e['joinUserCount'] == null ? '' : e['joinUserCount'].toString();
                            final id = int.tryParse((e['id'] ?? '').toString()) ?? 0;
                            return Card(
                                elevation: 0,
                                color: Colors.grey.shade50,
                                margin: const EdgeInsets.symmetric(vertical: 5),
                                child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: id > 0
                                        ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ActivityDetailPage(id: id)))
                                        : null,
                                    child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Row(children: [
                                          ClipRRect(
                                              borderRadius: BorderRadius.circular(8),
                                              child: (e['logo'] ?? '').toString().isEmpty
                                                  ? SizedBox(width: 56, height: 56, child: Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.event)))
                                                  : SizedBox(width: 56, height: 56, child: Image.network((e['logo']).toString(), fit: BoxFit.cover, errorBuilder: (c, o, s) => Container(color: Colors.blueGrey.shade100, child: const Icon(Icons.event))))),
                                          const SizedBox(width: 12),
                                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                            Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                            const SizedBox(height: 4),
                                            Text(st.length >= 16 ? st.substring(5, 16) : st, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                            const SizedBox(height: 4),
                                            Wrap(spacing: 6, runSpacing: 4, children: [
                                              if (e['auditPending'] == true)
                                                Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                    decoration: BoxDecoration(color: Colors.orange.withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                                                    child: Text('报名待审核', style: TextStyle(fontSize: 11, color: Colors.orange.shade800))),
                                              if (e['evalPending'] == true)
                                                Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                    decoration: BoxDecoration(color: Colors.teal.withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                                                    child: Text('待评价', style: TextStyle(fontSize: 11, color: Colors.teal.shade800))),
                                              if (status.isNotEmpty) Text(status, style: TextStyle(fontSize: 11, color: status == '报名中' ? Colors.green : Colors.grey.shade600)),
                                              if (join.isNotEmpty) Text('已报名 $join', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                            ]),
                                          ])),
                                        ]))));
                          })),
        ]));
  }

  Widget _tabBtn(int idx, String label) {
    final on = _tab == idx;
    return GestureDetector(
        onTap: () {
          if (_tab != idx) {
            setState(() => _tab = idx);
            _load();
          }
        },
        child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            decoration: BoxDecoration(
                color: on ? Theme.of(context).colorScheme.primary : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(16)),
            child: Text(label, style: TextStyle(fontSize: 13, color: on ? Colors.white : Colors.grey.shade800))));
  }
}

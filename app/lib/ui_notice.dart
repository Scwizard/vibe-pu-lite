import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_msg_read.dart';
import 'lib_web.dart';
import 'ui_message.dart' show SchoolMsgDetailPage;
import 'lib_appearance.dart';

/// 未读 = 服务端说未读 且 本地没标记过。
/// 服务端只有 isRead 字段、没有标记接口，两者叠加才与真实阅读状态一致。
bool _unreadOf(Map<String, dynamic> m, Set<String> read) {
  final key = (m['key'] ?? '').toString();
  if (read.contains(key)) return false;
  return m['serverRead'] != true;
}

/// 通知中心 —— 系统通知 + 校内通知合并成一条时间线（不再分类）。
///
/// 数据：`Api.msgFeed()`（apis/msg/notify/list 与 apis/msg/list 并行拉取后
/// 按时间倒序合并）。已读状态：服务端无标记接口，由 [MsgRead] 本地持久化，
/// 打开一条即标记，列表红点与角标同步消失。
class NoticePage extends StatefulWidget {
  const NoticePage({super.key});

  /// 未读数（给「我的」页面的铃铛角标用）。
  static Future<int> unreadCount() async {
    try {
      final f = await Api.msgFeed(page: 1, limit: 100);
      final read = await MsgRead.load();
      final list = (f['list'] as List).cast<Map<String, dynamic>>();
      return list.where((e) => _unreadOf(e, read)).length;
    } catch (_) {
      return 0;
    }
  }

  @override
  State<NoticePage> createState() => _NoticePageState();
}

class _NoticePageState extends State<NoticePage> {
  final List<Map<String, dynamic>> _items = [];
  Set<String> _read = {};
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
      final read = await MsgRead.load();
      final r = await Api.msgFeed(page: _page, limit: 20);
      final list = (r['list'] as List).cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _read = read;
        if (reset) _items.clear();
        _items.addAll(list);
        _more = r['more'] == true && list.isNotEmpty;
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

  int get _unread => _items.where((e) => _unreadOf(e, _read)).length;

  Future<void> _open(Map<String, dynamic> m) async {
    final key = (m['key'] ?? '').toString();
    if (key.isNotEmpty && !_read.contains(key)) {
      final next = await MsgRead.mark(key);
      if (mounted) setState(() => _read = next);
    }
    if (!mounted) return;
    if ((m['kind'] ?? '') == 'school') {
      final id = (m['schoolId'] ?? '').toString();
      if (id.isNotEmpty) {
        await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => SchoolMsgDetailPage(id: id)));
        _load(reset: true);
        return;
      }
    }
    final url = (m['jumpUrl'] ?? '').toString();
    if (url.isNotEmpty) {
      await PuWeb.open(url, (m['title'] ?? '').toString());
      if (mounted) _load(reset: true);
      return;
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text((m['title'] ?? '通知').toString()),
        content: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text((m['time'] ?? '').toString(),
                    style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 10),
                SelectableText((m['content'] ?? '').toString(),
                    style: const TextStyle(fontSize: 14, height: 1.7)),
              ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('知道了')),
        ],
      ),
    );
  }

  Future<void> _readAll() async {
    final keys = _items.map((e) => (e['key'] ?? '').toString())
        .where((e) => e.isNotEmpty);
    final next = await MsgRead.markAll(keys);
    if (!mounted) return;
    setState(() => _read = next);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已全部标记为已读')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('通知'),
        actions: [
          if (_unread > 0)
            TextButton(
              onPressed: _readAll,
              child: const Text('全部已读', style: TextStyle(fontSize: 13)),
            ),
        ],
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? _empty()
              : RefreshIndicator(
                  onRefresh: () => _load(reset: true),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.pixels > n.metrics.maxScrollExtent - 200) {
                        _load();
                      }
                      return false;
                    },
                    child: ListView.separated(
                      itemCount: _items.length + 2 + (_more ? 1 : 0),
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, indent: 68),
                      itemBuilder: (c, i) {
                        if (i == 0) return _summary();
                        if (i > _items.length) {
                          return _more
                              ? const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Center(
                                      child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))))
                              : const Padding(
                                  padding: EdgeInsets.all(14),
                                  child: Center(
                                      child: Text('没有更多了',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey))),
                                );
                        }
                        return _tile(_items[i - 1]);
                      },
                    ),
                  ),
                ),
    );
  }

  Widget _summary() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      color: Colors.grey.shade50,
      child: Row(children: [
        Icon(_unread > 0 ? Icons.mark_email_unread : Icons.drafts_outlined,
            size: 15,
            color: _unread > 0 ? kPrimary : Colors.grey),
        const SizedBox(width: 6),
        Text(_unread > 0 ? '$_unread 条未读' : '全部已读',
            style: TextStyle(
                fontSize: 12,
                color: _unread > 0 ? kPrimary : Colors.grey)),
        const Spacer(),
        Text('共 ${_items.length} 条',
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }

  Widget _tile(Map<String, dynamic> m) {
    final unread = _unreadOf(m, _read);
    final code = (m['code'] ?? '').toString();
    final (icon, color) = _iconOf(code);
    final time = (m['time'] ?? '').toString();
    return InkWell(
      onTap: () => _open(m),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text((m['title'] ?? '通知').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: unread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: unread ? Colors.black87 : Colors.black54)),
                    ),
                    if (unread) ...[
                      const SizedBox(width: 6),
                      Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                              color: Colors.red, shape: BoxShape.circle)),
                    ],
                  ]),
                  const SizedBox(height: 4),
                  Text((m['content'] ?? '').toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: unread ? Colors.black54 : Colors.grey)),
                  const SizedBox(height: 5),
                  Row(children: [
                    if ((m['kind'] ?? '') == 'school')
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                            color: Colors.teal.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(4)),
                        child: const Text('校内',
                            style: TextStyle(
                                fontSize: 9.5, color: Colors.teal)),
                      ),
                    Text(time,
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey)),
                  ]),
                ]),
          ),
        ]),
      ),
    );
  }

  static (IconData, Color) _iconOf(String code) {
    if (code.contains('activity_sign')) {
      return (Icons.how_to_reg_outlined, const Color(0xFF12B76A));
    }
    if (code.contains('activity_before') || code.contains('activity_start')) {
      return (Icons.alarm_outlined, const Color(0xFFFF8A00));
    }
    if (code.contains('activity_end')) {
      return (Icons.timer_off_outlined, const Color(0xFFEF6820));
    }
    if (code.contains('activity_pass') ||
        code.contains('activity_set_level') ||
        code.contains('activity_join')) {
      return (Icons.verified_outlined, kPrimary);
    }
    if (code.startsWith('school_')) {
      return (Icons.campaign_outlined, Colors.teal);
    }
    return (Icons.notifications_none, const Color(0xFF667085));
  }

  Widget _empty() {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.notifications_off_outlined,
            size: 48, color: Colors.grey.shade400),
        const SizedBox(height: 10),
        Text(_err.isEmpty ? '暂无通知' : _err,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Colors.grey)),
        if (_err.isNotEmpty) ...[
          const SizedBox(height: 12),
          OutlinedButton(
              onPressed: () => _load(reset: true), child: const Text('重试')),
        ],
      ]),
    );
  }
}

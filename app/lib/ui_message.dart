import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_web.dart';
import 'lib_appearance.dart';

/// 消息中心 — 对应官方 MessageAct：
///   校内通知 (SchoolMsgAct: 学校发文/学校通知/院系通知/其他)
///   系统消息 (SysMsgAct)
/// 未读角标来自 apis/msg/notify/count（官方 MessageAct.onResume 也是这一个）。
class MessageHubPage extends StatefulWidget {
  const MessageHubPage({super.key});

  @override
  State<MessageHubPage> createState() => _MessageHubPageState();
}

class _MessageHubPageState extends State<MessageHubPage> {
  int _sysUnread = 0;
  int _allUnread = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Future.wait([Api.msgUnreadSys(), Api.msgUnreadAll()]);
    if (!mounted) return;
    setState(() {
      _sysUnread = r[0];
      _allUnread = r[1];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('消息中心')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            _entry(
              icon: Icons.campaign_outlined,
              color: kPrimary,
              title: '校内通知',
              subtitle: '学校发文 · 学校通知 · 院系通知',
              badge: (_allUnread - _sysUnread) > 0 ? _allUnread - _sysUnread : 0,
              onTap: () async {
                await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SchoolMsgPage()));
                _load();
              },
            ),
            const Divider(height: 1, indent: 72),
            _entry(
              icon: Icons.notifications_outlined,
              color: const Color(0xFFFF8A00),
              title: '系统消息',
              subtitle: '签到提醒 · 审核结果 · 活动通知',
              badge: _sysUnread,
              onTap: () async {
                await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SysMsgPage()));
                _load();
              },
            ),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text(
                '系统消息由服务端推送，包含活动开始前提醒、签到/签退结果与审核通知。',
                style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entry({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required int badge,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(subtitle,
                      style:
                          const TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
          ),
          if (badge > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              constraints: const BoxConstraints(minWidth: 20),
              decoration: BoxDecoration(
                  color: Colors.red, borderRadius: BorderRadius.circular(10)),
              child: Text(badge > 99 ? '99+' : '$badge',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.white)),
            ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, color: Colors.grey),
        ]),
      ),
    );
  }
}

/// 校内通知 — 官方 SchoolMsgAct 的四个页签（type 1/2/3/4）
class SchoolMsgPage extends StatefulWidget {
  const SchoolMsgPage({super.key});

  @override
  State<SchoolMsgPage> createState() => _SchoolMsgPageState();
}

class _SchoolMsgPageState extends State<SchoolMsgPage>
    with SingleTickerProviderStateMixin {
  static const _tabs = [
    [1, '学校发文'],
    [2, '学校通知'],
    [3, '院系通知'],
    [4, '其他'],
  ];
  late final TabController _tc =
      TabController(length: _tabs.length, vsync: this);

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('校内通知'),
        bottom: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final t in _tabs) Tab(text: t[1] as String)],
        ),
      ),
      body: TabBarView(
        controller: _tc,
        children: [
          for (final t in _tabs) _SchoolMsgTab(type: t[0] as int),
        ],
      ),
    );
  }
}

class _SchoolMsgTab extends StatefulWidget {
  const _SchoolMsgTab({required this.type});
  final int type;

  @override
  State<_SchoolMsgTab> createState() => _SchoolMsgTabState();
}

class _SchoolMsgTabState extends State<_SchoolMsgTab>
    with AutomaticKeepAliveClientMixin {
  final List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _more = true;
  String _err = '';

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
      _err = '';
    }
    if (!_more && !reset) return;
    setState(() => _loading = true);
    try {
      final r = await Api.schoolMsgList(widget.type, page: _page);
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty) {
      return _Empty(
        text: _err.isEmpty ? '暂无通知' : _err,
        onRetry: _err.isEmpty ? null : () => _load(reset: true),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 200) _load();
          return false;
        },
        child: ListView.separated(
          itemCount: _items.length + (_more ? 1 : 0),
          separatorBuilder: (_, __) =>
              const Divider(height: 1, indent: 16, endIndent: 16),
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
            final m = _items[i];
            final title = (m['title'] ?? '').toString();
            final typeText = (m['typeText'] ?? '').toString();
            final summary =
                (m['shortX'] ?? m['content'] ?? '').toString().trim();
            final time = (m['updatedAt'] ?? '').toString();
            return ListTile(
              title: Text(title.isEmpty ? '通知' : title,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (summary.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13)),
                    ),
                  const SizedBox(height: 6),
                  Row(children: [
                    if (typeText.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                            color: kPrimary
                                .withOpacity(0.10),
                            borderRadius: BorderRadius.circular(4)),
                        child: Text(typeText,
                            style: TextStyle(
                                fontSize: 10, color: kPrimary)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(time,
                        style: const TextStyle(
                            fontSize: 11, color: Colors.grey)),
                  ]),
                ],
              ),
              isThreeLine: summary.isNotEmpty,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      SchoolMsgDetailPage(id: (m['id'] ?? '').toString()))),
            );
          },
        ),
      ),
    );
  }
}

/// 校内通知详情 — 官方 apis/msg/detail/{id}
class SchoolMsgDetailPage extends StatefulWidget {
  const SchoolMsgDetailPage({super.key, required this.id});
  final String id;

  @override
  State<SchoolMsgDetailPage> createState() => _SchoolMsgDetailPageState();
}

class _SchoolMsgDetailPageState extends State<SchoolMsgDetailPage> {
  Map<String, dynamic> _m = const {};
  bool _loading = true;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = '';
    });
    try {
      final m = await Api.schoolMsgDetail(widget.id);
      if (!mounted) return;
      setState(() {
        _m = m;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('通知详情')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err.isNotEmpty
              ? _Empty(text: _err, onRetry: _load)
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text((_m['title'] ?? '').toString(),
                            style: const TextStyle(
                                fontSize: 19, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text((_m['updatedAt'] ?? '').toString(),
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey)),
                        const SizedBox(height: 18),
                        SelectableText((_m['content'] ?? '').toString(),
                            style: const TextStyle(
                                fontSize: 15, height: 1.75)),
                      ]),
                ),
    );
  }
}

/// 系统消息 — 官方 SysMsgAct（apis/msg/notify/list）
class SysMsgPage extends StatefulWidget {
  const SysMsgPage({super.key});

  @override
  State<SysMsgPage> createState() => _SysMsgPageState();
}

class _SysMsgPageState extends State<SysMsgPage> {
  final List<Map<String, dynamic>> _items = [];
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
      final r = await Api.sysMsgList(page: _page);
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _open(Map<String, dynamic> m) {
    final url = (m['jumpUrl'] ?? '').toString();
    if (url.isEmpty) {
      // 无跳转的消息也要能看全文
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text((m['title'] ?? '消息').toString()),
          content: SingleChildScrollView(
              child: Text((m['content'] ?? '').toString(),
                  style: const TextStyle(height: 1.6))),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('知道了'))
          ],
        ),
      );
      return;
    }
    PuWeb.open(url, (m['title'] ?? '消息').toString());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('系统消息')),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? _Empty(
                  text: _err.isEmpty ? '暂无系统消息' : _err,
                  onRetry: _err.isEmpty ? null : () => _load(reset: true),
                )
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
                      itemCount: _items.length + (_more ? 1 : 0),
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, indent: 16, endIndent: 16),
                      itemBuilder: (c, i) {
                        if (i >= _items.length) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(
                                child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))),
                          );
                        }
                        final m = _items[i];
                        final unread = (m['isRead'] ?? 1).toString() != '1';
                        return ListTile(
                          leading: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                                color: const Color(0xFFFF8A00)
                                    .withOpacity(0.12),
                                borderRadius: BorderRadius.circular(10)),
                            child: const Icon(Icons.notifications_active,
                                size: 20, color: Color(0xFFFF8A00)),
                          ),
                          title: Row(children: [
                            Expanded(
                              child: Text((m['title'] ?? '').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600)),
                            ),
                            if (unread)
                              Container(
                                width: 7,
                                height: 7,
                                margin: const EdgeInsets.only(left: 6),
                                decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle),
                              ),
                          ]),
                          subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 3),
                                Text((m['content'] ?? '').toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13)),
                                const SizedBox(height: 5),
                                Text((m['createdAt'] ?? '').toString(),
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey)),
                              ]),
                          isThreeLine: true,
                          onTap: () => _open(m),
                        );
                      },
                    ),
                  ),
                ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.inbox_outlined, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ]),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_profile_user.dart';
import 'lib_appearance.dart';

/// 部落成员 level（int）→ 文案，对应官方 TribeMemberEntity.getLevelText()
String _levelText(dynamic raw) {
  if (raw == null) return '';
  final s = raw.toString().trim();
  final n = int.tryParse(s);
  if (n == null) return s; // 活动侧已经是中文（管理员/签到员）
  switch (n) {
    case 1:
      return '负责人';
    case 2:
      return '管理员';
    default:
      return '';
  }
}

/// 头像 + 姓名 + 副标题 通用成员行
Widget _memberRow(Map<String, dynamic> m,
    {VoidCallback? onTap, Widget? trailing}) {
  final logo = (m['logo'] ?? m['avatar'] ?? '').toString();
  final name = (m['realname'] ?? m['username'] ?? '').toString();
  final cls = (m['class'] ?? m['className'] ?? '').toString();
  final col = (m['college'] ?? m['departName'] ?? '').toString();
  final joined = (m['createdAt'] ?? '').toString();
  // 部落成员 level 是 int（1 负责人 / 2 管理员），活动成员 level 是中文串
  final rawLevel = m['level'];
  final level = _levelText(rawLevel);
  final sub = [cls, col].where((e) => e.isNotEmpty).join(' · ');
  return ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
    leading: CircleAvatar(
      radius: 20,
      backgroundColor: Colors.grey.shade200,
      backgroundImage: logo.isEmpty ? null : NetworkImage(logo),
      child: logo.isEmpty
          ? const Icon(Icons.person, size: 20, color: Colors.grey)
          : null,
    ),
    title: Row(children: [
      Flexible(
        child: Text(name.isEmpty ? '同学' : name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
      ),
      if (level.isNotEmpty) ...[
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
              color: kPrimary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(4)),
          child: Text(level,
              style: TextStyle(
                  fontSize: 9.5, color: kPrimary)),
        ),
      ],
    ]),
    subtitle: (sub.isEmpty && joined.isEmpty)
        ? null
        : Text([sub, if (joined.isNotEmpty) joined].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
    trailing: trailing,
    onTap: onTap,
  );
}

/// 通用分页列表骨架（成员/公告/部门）
class _PagedList extends StatefulWidget {
  const _PagedList({
    super.key,
    required this.fetcher,
    required this.rowBuilder,
    required this.emptyText,
    this.header,
  });

  final Future<Map<String, dynamic>> Function(int page) fetcher;
  final Widget Function(Map<String, dynamic>) rowBuilder;
  final String emptyText;
  final Widget? header;

  @override
  State<_PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<_PagedList> {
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
      final r = await widget.fetcher(_page);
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
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.inbox_outlined, size: 46, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(_err.isEmpty ? widget.emptyText : _err,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
          if (_err.isNotEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton(
                onPressed: () => _load(reset: true),
                child: const Text('重试')),
          ],
        ]),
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
          itemCount: _items.length + (_more ? 1 : 0) + (widget.header != null ? 1 : 0),
          separatorBuilder: (_, i) => const Divider(height: 1, indent: 64),
          itemBuilder: (c, i) {
            if (widget.header != null) {
              if (i == 0) return widget.header!;
              i -= 1;
            }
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
            return widget.rowBuilder(_items[i]);
          },
        ),
      ),
    );
  }
}

/// 部落成员 —— 官方 TribeMemberAct
class TribeMemberPage extends StatefulWidget {
  const TribeMemberPage({super.key, required this.tribeId});
  final int tribeId;

  @override
  State<TribeMemberPage> createState() => _TribeMemberPageState();
}

class _TribeMemberPageState extends State<TribeMemberPage> {
  String _key = '';
  int _ver = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('部落成员'),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt),
            tooltip: '加入申请',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TribeAuditPage(tribeId: widget.tribeId))),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜索成员',
                hintStyle: const TextStyle(fontSize: 13),
                prefixIcon: const Icon(Icons.search, size: 18),
                filled: true,
                fillColor: kSurface,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none),
              ),
              style: const TextStyle(fontSize: 13),
              onSubmitted: (v) => setState(() {
                _key = v.trim();
                _ver++;
              }),
            ),
          ),
        ),
      ),
      body: _PagedList(
        key: ValueKey('m$_ver'),
        emptyText: '暂无成员',
        fetcher: (p) =>
            Api.tribeMembers(widget.tribeId, page: p, key: _key),
        rowBuilder: (m) => _memberRow(m, onTap: () {
          final uid = (m['uid'] ?? m['id'] ?? '').toString();
          if (uid.isEmpty) return;
          Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => UserProfilePage(uid: uid)));
        }),
      ),
    );
  }
}

/// 加入申请审核 —— 官方 TribeAuditMemberAct
class TribeAuditPage extends StatefulWidget {
  const TribeAuditPage({super.key, required this.tribeId});
  final int tribeId;

  @override
  State<TribeAuditPage> createState() => _TribeAuditPageState();
}

class _TribeAuditPageState extends State<TribeAuditPage> {
  String _key = '';
  int _ver = 0;

  Future<void> _act(Map<String, dynamic> m, bool pass) async {
    final uid = (m['uid'] ?? m['id'] ?? '').toString();
    if (uid.isEmpty) return;
    if (!pass) {
      final reason = await showDialog<String>(
        context: context,
        builder: (_) {
          final c = TextEditingController();
          return AlertDialog(
            title: const Text('拒绝申请'),
            content: TextField(
                controller: c,
                decoration: const InputDecoration(hintText: '填写拒绝理由（可选）')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消')),
              ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(c.text.trim()),
                  child: const Text('确定')),
            ],
          );
        },
      );
      if (reason == null) return;
      try {
        await Api.tribeReject(widget.tribeId, [uid], reason: reason);
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已拒绝')));
        setState(() => _ver++);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
      return;
    }
    try {
      await Api.tribePass(widget.tribeId, [uid]);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已通过')));
      setState(() => _ver++);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('加入申请')),
      body: _PagedList(
        key: ValueKey('a$_ver'),
        emptyText: '暂无待审核申请',
        fetcher: (p) =>
            Api.tribeAuditList(widget.tribeId, page: p, key: _key),
        rowBuilder: (m) {
          final reason = (m['reason'] ?? m['joinMsg'] ?? '').toString();
          return Column(children: [
            _memberRow(m, trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              TextButton(
                  onPressed: () => _act(m, false),
                  child: const Text('拒绝',
                      style: TextStyle(fontSize: 12, color: Colors.grey))),
              ElevatedButton(
                  onPressed: () => _act(m, true),
                  style: ElevatedButton.styleFrom(
                      minimumSize: const Size(56, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 10)),
                  child:
                      const Text('通过', style: TextStyle(fontSize: 12))),
            ])),
            if (reason.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(64, 0, 14, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('申请理由：$reason',
                      style:
                          const TextStyle(fontSize: 11.5, color: Colors.grey)),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// 部落部门 —— 官方 TribeDepartAct
class TribeDepartPage extends StatefulWidget {
  const TribeDepartPage({super.key, required this.tribeId});
  final int tribeId;

  @override
  State<TribeDepartPage> createState() => _TribeDepartPageState();
}

class _TribeDepartPageState extends State<TribeDepartPage> {
  List<Map<String, dynamic>> _items = const [];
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
      final l = await Api.tribeDeparts(widget.tribeId);
      if (!mounted) return;
      setState(() {
        _items = l;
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
      appBar: AppBar(title: const Text('部门')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Text(_err.isEmpty ? '暂无部门' : _err,
                      style:
                          const TextStyle(fontSize: 13, color: Colors.grey)))
              : ListView.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, indent: 16),
                  itemBuilder: (c, i) {
                    final m = _items[i];
                    final name = (m['name'] ?? m['departName'] ?? '').toString();
                    final count =
                        (m['memberCount'] ?? m['userCount'] ?? '').toString();
                    return ListTile(
                      title: Text(name.isEmpty ? '部门' : name,
                          style: const TextStyle(fontSize: 14)),
                      subtitle: count.isEmpty
                          ? null
                          : Text('$count 人',
                              style: const TextStyle(
                                  fontSize: 11.5, color: Colors.grey)),
                      trailing: const Icon(Icons.chevron_right,
                          size: 18, color: Colors.grey),
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => TribeDepartMemberPage(
                                  tribeId: widget.tribeId,
                                  departId: (m['id'] ?? '').toString(),
                                  title: name))),
                    );
                  },
                ),
    );
  }
}

/// 部门成员
class TribeDepartMemberPage extends StatelessWidget {
  const TribeDepartMemberPage({
    super.key,
    required this.tribeId,
    required this.departId,
    this.title = '部门成员',
  });

  final int tribeId;
  final String departId;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title.isEmpty ? '部门成员' : title)),
      body: _PagedList(
        emptyText: '该部门暂无成员',
        fetcher: (p) => Api.tribeDepartMembers(tribeId, departId, page: p),
        rowBuilder: (m) => _memberRow(m, onTap: () {
          final uid = (m['uid'] ?? m['id'] ?? '').toString();
          if (uid.isEmpty) return;
          Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => UserProfilePage(uid: uid)));
        }),
      ),
    );
  }
}

/// 部落公告 —— 官方 TribeNewsAct
class TribeNewsPage extends StatefulWidget {
  const TribeNewsPage({super.key, required this.tribeId});
  final int tribeId;

  @override
  State<TribeNewsPage> createState() => _TribeNewsPageState();
}

class _TribeNewsPageState extends State<TribeNewsPage> {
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
      final r = await Api.tribeSection('news/list', widget.tribeId,
          page: _page, limit: 20);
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
    return Scaffold(
      appBar: AppBar(title: const Text('部落公告')),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Text(_err.isEmpty ? '暂无公告' : _err,
                      style:
                          const TextStyle(fontSize: 13, color: Colors.grey)))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _items.length,
                  itemBuilder: (c, i) {
                    final n = _items[i];
                    final title = (n['title'] ?? '').toString();
                    final content = (n['content'] ?? '').toString();
                    final time = (n['createdAt'] ?? n['updatedAt'] ?? '')
                        .toString();
                    return Card(
                      elevation: 0,
                      color: kSurface,
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade200)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child:
                            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(title.isEmpty ? '公告' : title,
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Text(content,
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, height: 1.6)),
                          if (time.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(time,
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.grey)),
                          ],
                        ]),
                      ),
                    );
                  },
                ),
    );
  }
}

/// 部落相册 —— 官方 TribeGalleryAct（宫格 + 大图预览）
class TribeGalleryPage extends StatefulWidget {
  const TribeGalleryPage({super.key, required this.tribeId});
  final int tribeId;

  @override
  State<TribeGalleryPage> createState() => _TribeGalleryPageState();
}

class _TribeGalleryPageState extends State<TribeGalleryPage> {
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
      final r = await Api.tribeSection('gallery/list', widget.tribeId,
          page: _page, limit: 40);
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

  String _url(Map<String, dynamic> m) =>
      (m['url'] ?? m['picUrl'] ?? m['name'] ?? '').toString();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('部落相册')),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Text(_err.isEmpty ? '暂无照片' : _err,
                      style:
                          const TextStyle(fontSize: 13, color: Colors.grey)))
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.pixels >
                        n.metrics.maxScrollExtent - 200) {
                      _load();
                    }
                    return false;
                  },
                  child: GridView.builder(
                    padding: const EdgeInsets.all(4),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 4,
                            crossAxisSpacing: 4),
                    itemCount: _items.length + (_more ? 1 : 0),
                    itemBuilder: (c, i) {
                      if (i >= _items.length) {
                        return const Center(
                            child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2)));
                      }
                      final u = _url(_items[i]);
                      return GestureDetector(
                        onTap: () => showDialog(
                          context: context,
                          builder: (_) => Dialog(
                            backgroundColor: Colors.black,
                            insetPadding: const EdgeInsets.all(8),
                            child: InteractiveViewer(
                              child: Image.network(u,
                                  fit: BoxFit.contain,
                                  errorBuilder: (c2, o, s) => const SizedBox(
                                      height: 200,
                                      child: Center(
                                          child: Icon(Icons.broken_image,
                                              color: Colors.grey)))),
                            ),
                          ),
                        ),
                        child: Image.network(u,
                            fit: BoxFit.cover,
                            errorBuilder: (c2, o, s) => Container(
                                color: Colors.grey.shade200,
                                child: const Icon(Icons.broken_image,
                                    size: 18, color: Colors.grey))),
                      );
                    },
                  ),
                ),
    );
  }
}

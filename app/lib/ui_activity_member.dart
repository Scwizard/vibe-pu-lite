import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_profile_user.dart';
import 'lib_appearance.dart';

/// 活动成员 — 官方 ActivityMemberAct / AllPlayerAct
/// 接口：POST apis/activity/member {activityId,page,limit}
/// 字段：uid, realname, logo, level(管理员/签到员), signName, class, major,
///       college, year, credit, multiSignOkCount
class ActivityMemberPage extends StatefulWidget {
  const ActivityMemberPage(
      {super.key, required this.activityId, this.title = '活动成员'});

  final int activityId;
  final String title;

  @override
  State<ActivityMemberPage> createState() => _ActivityMemberPageState();
}

class _ActivityMemberPageState extends State<ActivityMemberPage> {
  final List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _more = true;
  String _err = '';
  int _total = 0;
  String _kw = '';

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
      final r = await Api.activityMembers(widget.activityId, page: _page);
      final list = (r['list'] as List).cast<Map<String, dynamic>>();
      final pi = (r['pageInfo'] as Map).cast<String, dynamic>();
      final total = int.tryParse((pi['total'] ?? 1).toString()) ?? 1;
      final count = int.tryParse((pi['count'] ?? 0).toString()) ?? 0;
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(list);
        if (reset) _total = count;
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

  List<Map<String, dynamic>> get _shown {
    if (_kw.isEmpty) return _items;
    final k = _kw.toLowerCase();
    return _items.where((m) {
      final n = (m['realname'] ?? '').toString().toLowerCase();
      final c = (m['class'] ?? '').toString().toLowerCase();
      final cl = (m['college'] ?? '').toString().toLowerCase();
      return n.contains(k) || c.contains(k) || cl.contains(k);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜索姓名 / 班级 / 学院',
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
              onChanged: (v) => setState(() => _kw = v.trim()),
            ),
          ),
        ),
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.group_off, size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text(_err.isEmpty ? '暂无成员' : _err,
                      style:
                          const TextStyle(fontSize: 13, color: Colors.grey)),
                  if (_err.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: () => _load(reset: true),
                        child: const Text('重试')),
                  ],
                ]))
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
                      itemCount: shown.length + 2 + (_more ? 1 : 0),
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, indent: 68),
                      itemBuilder: (c, i) {
                        if (i == 0) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                            child: Text(
                                '${_total > 0 ? _total : shown.length} 位成员'
                                '${_kw.isEmpty ? "" : " · 匹配 ${shown.length}"}',
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey)),
                          );
                        }
                        if (i > shown.length) {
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
                        final m = shown[i - 1];
                        return _memberTile(m);
                      },
                    ),
                  ),
                ),
    );
  }

  Widget _memberTile(Map<String, dynamic> m) {
    final logo = (m['logo'] ?? '').toString();
    final name = (m['realname'] ?? '').toString();
    final level = (m['level'] ?? '').toString();
    final cls = (m['class'] ?? '').toString();
    final major = (m['major'] ?? '').toString();
    final college = (m['college'] ?? '').toString();
    final signName = (m['signName'] ?? '').toString();
    final credit = (m['credit'] ?? '').toString();
    final sub = [cls, major.isEmpty ? college : major]
        .where((e) => e.isNotEmpty)
        .join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: Colors.grey.shade200,
        backgroundImage: logo.isEmpty ? null : NetworkImage(logo),
        child: logo.isEmpty
            ? const Icon(Icons.person, size: 22, color: Colors.grey)
            : null,
      ),
      title: Row(children: [
        Flexible(
          child: Text(name.isEmpty ? '同学' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        if (level.isNotEmpty) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
                color: level.contains('管理')
                    ? const Color(0xFFFF8A00).withOpacity(0.14)
                    : kPrimary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(4)),
            child: Text(level,
                style: TextStyle(
                    fontSize: 9.5,
                    color: level.contains('管理')
                        ? const Color(0xFFFF8A00)
                        : kPrimary)),
          ),
        ],
      ]),
      subtitle: (sub.isEmpty && signName.isEmpty)
          ? null
          : Text(
              [sub, if (signName.isNotEmpty) signName,
               if (credit.isNotEmpty && credit != '0') '学时 ' + credit]
                  .where((e) => e.isNotEmpty)
                  .join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
      trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
      onTap: () {
        final uid = (m['uid'] ?? '').toString();
        if (uid.isEmpty || uid == '0') return;
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => UserProfilePage(uid: uid)));
      },
    );
  }
}

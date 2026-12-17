import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_post_detail.dart';
import 'lib_appearance.dart';

/// Other user profile — official: apis/other/index + follow + posts/tribes/activities.
class UserProfilePage extends StatefulWidget {
  final String uid;
  final String? name;
  const UserProfilePage({super.key, required this.uid, this.name});

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  Map<String, dynamic> _idx = const {};
  Map<String, dynamic> _ui = const {};
  int _tab = 0;
  bool _loading = true;
  bool _following = false;
  bool _followBack = false; // 对方关注了我（官方: 回关）
  bool _acting = false;

  List<Map<String, dynamic>> _posts = [];
  int _postPage = 0;
  bool _postLoading = false;

  List<Map<String, dynamic>> _tribes = [];
  bool _tribeLoading = false;

  List<Map<String, dynamic>> _acts = [];
  int _actPage = 0;
  bool _actLoading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        Api.otherIndex(widget.uid),
        // legacy profile is a bonus (sign/face fallback) — never let it
        // break the whole page
        Api.otherUserInfo(widget.uid)
            .catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final idx = results[0] as Map<String, dynamic>;
      setState(() {
        _idx = idx;
        _ui = results[1] as Map<String, dynamic>;
        // official semantics: isFollowee==1 => 我关注了他（按钮 已关注/取消关注）
        //                   isFollower==1 => 他关注了我（按钮 回关）
        _following = _truthy(idx['isFollowee']);
        _followBack = !_following && _truthy(idx['isFollower']);
        _loading = false;
      });
      _loadPosts();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadPosts() async {
    if (_postLoading) return;
    setState(() => _postLoading = true);
    try {
      final page = _postPage + 1;
      final list = await Api.otherWeibo(widget.uid, page: page);
      if (!mounted) return;
      setState(() {
        _posts = <Map<String, dynamic>>[..._posts, ...list];
        _postPage = page;
        _postLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _postLoading = false);
    }
  }

  Future<void> _loadTribes() async {
    if (_tribeLoading) return;
    setState(() => _tribeLoading = true);
    try {
      _tribes = await Api.otherTribes(widget.uid);
      if (mounted) setState(() => _tribeLoading = false);
    } catch (_) {
      if (mounted) setState(() => _tribeLoading = false);
    }
  }

  Future<void> _loadActs() async {
    if (_actLoading) return;
    setState(() => _actLoading = true);
    try {
      final page = _actPage + 1;
      final list = await Api.otherActivities(widget.uid, page: page);
      if (!mounted) return;
      setState(() {
        _acts = <Map<String, dynamic>>[..._acts, ...list];
        _actPage = page;
        _actLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _actLoading = false);
    }
  }

  Future<void> _toggleFollow() async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      if (_following) {
        await Api.unfollow(widget.uid);
        if (mounted) setState(() => _following = false);
      } else {
        await Api.follow(widget.uid);
        if (mounted) setState(() {
          _following = true;
          _followBack = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  String _avatar() {
    final av = _idx['avatar'];
    if (av is Map && (av['path'] ?? '').toString().isNotEmpty) {
      return (av['path']).toString();
    }
    return (_ui['face'] ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    final nickname = (idx_name());
    final realname = (_idx['realname'] ?? '').toString();
    final school = (_idx['school'] ?? '').toString();
    final year = (_idx['year'] ?? '').toString();
    final fcount = (_idx['followerCount'] ?? '0').toString();
    final ecount = (_idx['followeeCount'] ?? '0').toString();
    final sign = (_ui['sign'] ?? '').toString();

    return Scaffold(
      appBar: AppBar(title: Text(widget.name?.isNotEmpty == true ? widget.name! : (nickname.isNotEmpty ? nickname : '个人主页'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Column(children: [
                // header
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      CircleAvatar(
                          radius: 32,
                          backgroundColor: Colors.blueGrey.shade100,
                          child: ClipOval(
                              child: Image.network(_avatar(),
                                  width: 64,
                                  height: 64,
                                  fit: BoxFit.cover,
                                  errorBuilder: (c, o, s) =>
                                      const Icon(Icons.person, size: 30)))),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(nickname.isNotEmpty ? nickname : realname,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 4),
                                Text(
                                    [school, year.isNotEmpty ? year + '级' : '']
                                        .where((x) => x.isNotEmpty)
                                        .join(' · '),
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.grey)),
                                if (sign.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(sign,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey)),
                                ],
                              ])),
                      OutlinedButton(
                          onPressed: _acting ? null : _toggleFollow,
                          style: OutlinedButton.styleFrom(
                              foregroundColor: _following
                                  ? Colors.grey
                                  : kPrimary,
                              side: BorderSide(
                                  color: _following
                                      ? Colors.grey.shade400
                                      : kPrimary)),
                          child: Text(_following
                              ? '已关注'
                              : (_followBack ? '回关' : '关注'),
                              style: const TextStyle(fontSize: 13))),
                    ])),
                Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
                      TextButton(
                          onPressed: () {
                            setState(() => _tab = 0);
                            if (_posts.isEmpty && !_postLoading) _loadPosts();
                          },

                          child: Text('动态',
                              style: TextStyle(
                                  fontSize: 13,
                                  color: _tab == 0
                                      ? kPrimary
                                      : Colors.grey,
                                  fontWeight: _tab == 0
                                      ? FontWeight.bold
                                      : FontWeight.normal))),
                      TextButton(
                          onPressed: () {
                            setState(() => _tab = 1);
                            if (_tribes.isEmpty && !_tribeLoading) _loadTribes();
                          },

                          child: Text('部落',
                              style: TextStyle(
                                  fontSize: 13,
                                  color: _tab == 1
                                      ? kPrimary
                                      : Colors.grey,
                                  fontWeight: _tab == 1
                                      ? FontWeight.bold
                                      : FontWeight.normal))),
                      TextButton(
                          onPressed: () {
                            setState(() => _tab = 2);
                            if (_acts.isEmpty && !_actLoading) _loadActs();
                          },

                          child: Text('活动',
                              style: TextStyle(
                                  fontSize: 13,
                                  color: _tab == 2
                                      ? kPrimary
                                      : Colors.grey,
                                  fontWeight: _tab == 2
                                      ? FontWeight.bold
                                      : FontWeight.normal))),
                      const Spacer(),
                      Text('关注 ' + ecount + '  粉丝 ' + fcount,
                          style: const TextStyle(
                              fontSize: 11, color: Colors.grey)),
                    ])),
                const Divider(height: 1),
                Expanded(
                    child: _tab == 0
                        ? _postsTab()
                        : _tab == 1
                            ? _tribesTab()
                            : _actsTab()),
              ]),
            ),
    );
  }

  bool _truthy(dynamic v) {
    if (v is bool) return v;
    final s = (v ?? '').toString();
    return s == '1' || s.toLowerCase() == 'true';
  }

  String idx_name() => (_idx['nickname'] ?? '').toString();

  Widget _postsTab() {
    if (_posts.isEmpty && !_postLoading) {
      return const Center(
          child: Text('暂无动态',
              style: TextStyle(color: Colors.grey, fontSize: 13)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _posts.length,
      itemBuilder: (c, i) {
        final p = _posts[i];
        return Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 1,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10), side: BorderSide.none),
            child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PostDetailPage(
                        weiboId: (p['weibo_id'] ?? '').toString()))),
                child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((p['content'] ?? '').toString(),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13)),
                          const SizedBox(height: 6),
                          Text((p['ctime'] ?? '').toString(),
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.grey)),
                        ]))));
      },
    );
  }

  Widget _tribesTab() {
    if (_tribes.isEmpty && !_tribeLoading) {
      return const Center(
          child: Text('暂无部落',
              style: TextStyle(color: Colors.grey, fontSize: 13)));
    }
    if (_tribeLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _tribes.length,
      itemBuilder: (c, i) {
        final t = _tribes[i];
        return Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 1,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10), side: BorderSide.none),
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.blueGrey.shade100,
                      child: ClipOval(child: Image.network(
                          (t['logo'] ?? '').toString(),
                          width: 36, height: 36, fit: BoxFit.cover,
                          errorBuilder: (c, o, s) => const Icon(Icons.groups,
                              size: 16, color: Colors.blueGrey)))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text((t['name'] ?? '').toString(),
                          style: const TextStyle(fontSize: 13))),
                ])));
      },
    );
  }

  Widget _actsTab() {
    if (_acts.isEmpty && !_actLoading) {
      return const Center(
          child: Text('暂无活动',
              style: TextStyle(color: Colors.grey, fontSize: 13)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _acts.length,
      itemBuilder: (c, i) {
        final a = _acts[i];
        return Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 1,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10), side: BorderSide.none),
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text((a['name'] ?? '').toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text((a['startTime'] ?? '').toString(),
                          style: const TextStyle(
                              fontSize: 11, color: Colors.grey)),
                    ])));
      },
    );
  }
}

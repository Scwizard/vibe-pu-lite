import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_web.dart';
import 'ui_profile_user.dart';
import 'lib_appearance.dart';

/// Post detail — full page (no scrim): content, images, like, comments.
class PostDetailPage extends StatefulWidget {
  final String weiboId;
  const PostDetailPage({super.key, required this.weiboId});

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  Map<String, dynamic> _post = const {};
  List<Map<String, dynamic>> _comments = [];
  int _commentPage = 0;
  bool _commentMore = false;
  bool _commentLoading = false;
  bool _loading = true;
  bool _liking = false;
  String? _err;
  final _commentCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  bool get _hearted => (_post['is_hearted'] ?? '0').toString() == '1';
  int get _heartCount => int.tryParse((_post['heart'] ?? '0').toString()) ?? 0;

  bool get _isMine =>
      Api.s.uid.isNotEmpty && (_post['uid'] ?? '').toString() == Api.s.uid;

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
              title: const Text('删除帖子'),
              content: const Text('确定删除这条动态吗？删除后不可恢复。'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('取消')),
                TextButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('删除',
                        style: TextStyle(color: Colors.red))),
              ],
            ));
    if (ok != true) return;
    try {
      await Api.deleteWeibo(widget.weiboId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已删除')));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('删除失败: $e')));
      }
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      _post = await Api.weiboContent(widget.weiboId);
      if (mounted) setState(() => _loading = false);
      _loadComments();
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadComments() async {
    if (_commentLoading) return;
    setState(() => _commentLoading = true);
    try {
      final page = _commentPage + 1;
      final list = await Api.weiboCommentList(widget.weiboId, page: page);
      if (!mounted) return;
      setState(() {
        _comments = <Map<String, dynamic>>[..._comments, ...list];
        _commentPage = page;
        _commentMore = list.length >= 10;
        _commentLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _commentLoading = false);
    }
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    setState(() => _liking = true);
    final wasHearted = _hearted;
    try {
      final ok = await Api.weiboHeart(widget.weiboId, wasHearted ? 2 : 1);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _post = {
            ..._post,
            'is_hearted': wasHearted ? '0' : '1',
            'heart': (_heartCount + (wasHearted ? -1 : 1)).toString(),
          };
        });
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('操作失败，请重试')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('操作失败: ' + e.toString())));
      }
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    try {
      final ok = await Api.doWeiboComment(widget.weiboId, text);
      if (!mounted) return;
      if (ok) {
        _commentCtrl.clear();
        setState(() {
          _commentPage = 0;
          _comments = [];
        });
        _loadComments();
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('评论失败')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('评论失败: ' + e.toString())));
      }
    }
  }

  Widget _img(String url) {
    if (url.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(url,
            width: double.infinity,
            height: 220,
            fit: BoxFit.cover,
            errorBuilder: (c, o, s) => const SizedBox.shrink()));
  }

  void _preview(String url) {
    if (url.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => _ImagePreviewPage(url: url)));
  }

  void _openProfile() {
    final uid = (_post['uid'] ?? '').toString();
    if (uid.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            UserProfilePage(uid: uid, name: (_post['uname'] ?? '').toString())));
  }

  @override
  Widget build(BuildContext context) {
    final content = (_post['content'] ?? '').toString();
    final uname = (_post['uname'] ?? '').toString();
    final face = (_post['face'] ?? '').toString();
    final ctime = (_post['ctime'] ?? '').toString();
    final imgs = (_post['images'] as List?) ?? const [];
    final imgsPair = <List<String>>[]; // [thumb, full]
    for (final e in imgs) {
      if (e is String) {
        if (e.isNotEmpty) imgsPair.add([e, e]);
      } else if (e is Map) {
        final thumb = (e['thumbmiddleurl'] ?? '').toString();
        final full = (e['picurl'] ?? '').toString();
        final t = thumb.isNotEmpty ? thumb : full;
        final f = full.isNotEmpty ? full : thumb;
        if (t.isNotEmpty) imgsPair.add([t, f]);
      }
    }
    final themes = _post['themes'];
    final themeName = themes is Map ? (themes['name'] ?? '').toString() : '';
    final faces = (_post['heart_faces'] as List?) ?? const [];

    return Scaffold(
      appBar: AppBar(
          title: const Text('帖子详情'),
          actions: _isMine
              ? [IconButton(icon: const Icon(Icons.delete_outline),
                  tooltip: '删除', onPressed: _delete)]
              : null),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_err!,
                        style: const TextStyle(color: Colors.red, fontSize: 12)),
                    const SizedBox(height: 10),
                    ElevatedButton(onPressed: _load, child: const Text('重试')),
                  ])))
              : SafeArea(
                  child: Column(children: [
                    Expanded(
                        child: ListView(padding: const EdgeInsets.all(14), children: [
                          InkWell(
                              onTap: _openProfile,
                              child: Row(children: [
                                CircleAvatar(
                                    radius: 20,
                                    backgroundColor: Colors.blueGrey.shade100,
                                    child: face.isNotEmpty
                                        ? ClipOval(child: Image.network(face,
                                            width: 40, height: 40,
                                            fit: BoxFit.cover,
                                            errorBuilder: (c, o, s) =>
                                                const Icon(Icons.person, size: 20,
                                                    color: Colors.blueGrey)))
                                        : const Icon(Icons.person, size: 20,
                                            color: Colors.blueGrey)),
                                const SizedBox(width: 10),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(uname,
                                              style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight:
                                                      FontWeight.w600)),
                                          Text(ctime,
                                              style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.grey)),
                                        ])),
                              ])),
                          const SizedBox(height: 12),
                          Text(content,
                              style: const TextStyle(fontSize: 15, height: 1.45)),
                          if (themeName.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                        color: kPrimary
                                            .withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(10)),
                                    child: Text('#' + themeName,
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: kPrimary)))),
                          for (var ii = 0; ii < imgsPair.length; ii++)
                            Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: GestureDetector(
                                    onTap: () => _preview(imgsPair[ii][1]),
                                    child: _img(imgsPair[ii][0]))),
                          if (faces.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Row(children: [
                              const Icon(Icons.favorite, size: 14,
                                  color: Colors.red),
                              const SizedBox(width: 4),
                              const Text(' 点赞了',
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.grey)),
                              const SizedBox(width: 8),
                              for (var i = 0; i < faces.length && i < 5; i++) ...[
                                CircleAvatar(
                                    radius: 12,
                                    backgroundColor: Colors.blueGrey.shade100,
                                    child: ClipOval(
                                        child: Image.network(
                                            (faces[i]).toString(),
                                            width: 24, height: 24,
                                            fit: BoxFit.cover,
                                            errorBuilder: (c, o, s) =>
                                                const Icon(Icons.person, size: 12,
                                                    color: Colors.blueGrey)))),
                                const SizedBox(width: 4),
                              ],
                            ]),
                          ],
                          const Divider(height: 24),
                          Text('评论 ' + _comments.length.toString(),
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          if (_comments.isEmpty && !_commentLoading)
                            const Padding(
                                padding: EdgeInsets.all(12),
                                child: Center(child: Text('暂无评论',
                                    style: TextStyle(
                                        color: Colors.grey, fontSize: 12)))),
                          for (final cm in _comments)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      CircleAvatar(
                                          radius: 14,
                                          backgroundColor: Colors.blueGrey.shade100,
                                          child: ClipOval(
                                              child: Image.network(
                                                  (cm['face'] ?? '')
                                                      .toString(),
                                                  width: 28, height: 28,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (c, o, s) =>
                                                      const Icon(Icons.person,
                                                          size: 14,
                                                          color: Colors.blueGrey)))),
                                      const SizedBox(width: 8),
                                      Expanded(child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text((cm['uname'] ?? '').toString(),
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            const SizedBox(height: 2),
                                            Text((cm['content'] ?? '').toString(),
                                                style: const TextStyle(
                                                    fontSize: 13)),
                                            const SizedBox(height: 2),
                                            Text((cm['ctime'] ?? '').toString(),
                                                style: const TextStyle(
                                                    fontSize: 10,
                                                    color: Colors.grey)),
                                          ])),
                                    ])),
                          if (_commentMore || _commentLoading)
                            Center(
                                child: _commentLoading
                                    ? const SizedBox(
                                        width: 18, height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2))
                                    : TextButton(
                                        onPressed: _loadComments,
                                        child: const Text('加载更多评论'))),
                        ])),
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: OutlinedButton.icon(
                                onPressed: _liking ? null : _toggleLike,
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: _hearted
                                        ? Colors.red
                                        : Colors.black87),
                                icon: Icon(_hearted
                                    ? Icons.favorite
                                    : Icons.favorite_border),
                                label: Text('点赞 ' + _heartCount.toString())))),
                    Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                        child: Row(children: [
                          Expanded(
                              child: TextField(
                                  controller: _commentCtrl,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: (_) => _sendComment(),
                                  decoration: const InputDecoration(
                                      hintText: '说点什么...',
                                      isDense: true,
                                      filled: true,
                                      contentPadding: EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 10),
                                      border: OutlineInputBorder(
                                          borderRadius: BorderRadius.all(Radius.circular(20)),
                                          borderSide: BorderSide.none)))),
                          const SizedBox(width: 10),
                          IconButton.filled(
                              onPressed: _sendComment,
                              icon: const Icon(Icons.send)),
                        ])),
                  ]),
                ),
    );
  }
}


/// Full-screen image preview with a download-to-gallery action.
class _ImagePreviewPage extends StatefulWidget {
  final String url;
  const _ImagePreviewPage({required this.url});

  @override
  State<_ImagePreviewPage> createState() => _ImagePreviewPageState();
}

class _ImagePreviewPageState extends State<_ImagePreviewPage> {
  bool _busy = false;

  Future<void> _download() async {
    if (_busy) return;
    setState(() => _busy = true);
    final msg = await PuWeb.download(widget.url);
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('图片预览', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
              tooltip: '保存到相册',
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.download),
              onPressed: _download),
        ],
      ),
      body: Center(
          child: Image.network(widget.url,
              fit: BoxFit.contain,
              errorBuilder: (c, o, s) => const Text('图片加载失败',
                  style: TextStyle(color: Colors.white70)))),
    );
  }
}

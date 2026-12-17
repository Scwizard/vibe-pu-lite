import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'lib_api.dart';
import 'ui_tribe_pages.dart';
import 'lib_appearance.dart';

/// 二课部落 detail (official TribeDetailAct).
/// Header + 动态(news) + 相册(gallery) + 成员(memberList) + 加入/退出.
///
/// Join model (official):
///  - not member  -> "申请加入" (tribeJoin, server auto-fills profile; if the
///    tribe needs an application it goes to audit, else joined directly).
///  - applicant   -> "已申请，待审核" (cancel via tribeCancel).
///  - member      -> "已加入" + 退出部落 (tribeExit).
class TribeDetailPage extends StatefulWidget {
  const TribeDetailPage({super.key, required this.id});
  final int id;
  @override
  State<TribeDetailPage> createState() => _TribeDetailPageState();
}

class _TribeDetailPageState extends State<TribeDetailPage> {
  Map<String, dynamic> _info = const {};
  Map<String, dynamic>? _joinInfo; // non-null => has an application record
  bool _loading = true;
  String? _err;

  // sections
  List<Map<String, dynamic>> _news = const [];
  List<Map<String, dynamic>> _gallery = const [];
  List<Map<String, dynamic>> _members = const [];
  bool _sectionLoaded = false;

  int _joinStatus = 0; // from info: 1 not-joined, 3 member (official semantics)
  bool _joining = false;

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
      final info = await Api.tribeInfo(widget.id);
      if (!mounted) return;
      final ji = await Api.tribeJoinInfo(widget.id);
      if (!mounted) return;
      setState(() {
        _info = info;
        _joinInfo = ji;
        _joinStatus = (info['joinStatus'] ?? 0).toString() == '3' ? 3 : 0;
        _loading = false;
      });
      _loadSections();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = e.toString();
      });
    }
  }

  Future<void> _loadSections() async {
    final id = widget.id;
    try {
      final n = await Api.tribeSection('news/list', id, limit: 10);
      final g = await Api.tribeSection('gallery/list', id, limit: 12);
      final m = await Api.tribeSection('memberList', id, limit: 30);
      if (!mounted) return;
      setState(() {
        _news = n['list'] as List<Map<String, dynamic>>;
        _gallery = g['list'] as List<Map<String, dynamic>>;
        _members = m['list'] as List<Map<String, dynamic>>;
        _sectionLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _sectionLoaded = true);
    }
  }

  Future<void> _join() async {
    if (_joining) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('申请加入该部落'),
        content: Text('确认申请加入「${_info['name']}」吗？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true), child: const Text('确认申请')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _joining = true);
    try {
      await Api.tribeJoin(widget.id, reason: '通过PU-Lite申请加入', hobby: '');
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已提交加入申请')));
      setState(() => _joining = false);
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _joining = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('申请失败：$e')));
    }
  }

  Future<void> _cancelJoin() async {
    if (_joining) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('取消申请'),
        content: const Text('确认取消加入申请吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('确认取消')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _joining = true);
    try {
      await Api.tribeCancel(widget.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已取消申请')));
      setState(() => _joining = false);
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _joining = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('操作失败：$e')));
    }
  }

  Future<void> _exit() async {
    if (_joining) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出部落'),
        content: Text('确认退出「${_info['name']}」吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('确认退出')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _joining = true);
    try {
      await Api.tribeExit(widget.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已退出部落')));
      setState(() => _joining = false);
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _joining = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('操作失败：$e')));
    }
  }

  /// Always force the CDN (Qiniu) to serve a resized copy — bare picUrl
  /// values are full-size originals; downloading/decoding all of them at
  /// once made every gallery tile fail. (official app always appends this)
  String _img(String u, {int w = 200, int h = 200}) {
    if (u.isEmpty) return u;
    if (u.contains('imageView2/')) {
      return u.replaceFirst(RegExp('imageView2/[^?&]*'), 'imageView2/0/w/$w/h/$h');
    }
    return u + (u.contains('?') ? '&' : '?') + 'imageView2/0/w/$w/h/$h';
  }

  /// UA header for image requests (CDN-friendly; some networks filter it).
  static const Map<String, String> _imgHeaders = {
    'User-Agent':
        'Dalvik/2.1.0 (Linux; U; Android 14; PU)',
  };

  Widget _chip(String text, Color c) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withOpacity(0.1), borderRadius: BorderRadius.circular(4)),
      child: Text(text, style: TextStyle(fontSize: 11, color: c)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = (_info['name'] ?? '').toString();
    final logo = (_info['logo'] ?? '').toString();
    final college = (_info['college'] ?? '').toString();
    final typeName = (_info['typeName'] ?? '').toString();
    final categoryName = (_info['categoryName'] ?? '').toString();
    final activeNum = (_info['activeNum'] ?? '0').toString();
    final memberCount = (_info['memberCount'] ?? '0').toString();
    final intro = (_info['intro'] ?? '').toString();
    final chair = (_info['chair'] ?? '').toString();
    final faceAvatars = (_info['memberList'] is List)
        ? (_info['memberList'] as List).take(6).map((e) => e.toString()).toList()
        : <String>[];

    return Scaffold(
      appBar: AppBar(title: Text('部落 · $name')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                        const SizedBox(height: 10),
                        ElevatedButton(onPressed: _load, child: const Text('重试')),
                      ])))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                    children: [
                      // header
                      Card(
                          elevation: 1,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide.none),
                          child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(children: [
                                Row(children: [
                                  ClipOval(
                                      child: SizedBox(
                                          width: 64,
                                          height: 64,
                                          child: Image.network(logo, width: 64, height: 64, fit: BoxFit.cover,
                                              headers: _TribeDetailPageState._imgHeaders, cacheWidth: 160, cacheHeight: 160,
                                              errorBuilder: (c, o, s) => Container(color: Colors.blueGrey.shade100,
                                                  child: const Icon(Icons.groups, color: Colors.blueGrey))))),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 6),
                                        Wrap(spacing: 6, runSpacing: 6, children: [
                                          if (typeName.isNotEmpty) _chip(typeName, Colors.blue),
                                          if (categoryName.isNotEmpty) _chip(categoryName, Colors.teal),
                                          if (college.isNotEmpty) _chip(college, Colors.orange),
                                        ]),
                                      ])),
                                ]),
                                if (intro.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Text(intro, style: const TextStyle(fontSize: 13, height: 1.4)),
                                ],
                                if (faceAvatars.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Row(children: [
                                    for (var i = 0; i < faceAvatars.length; i++)
                                      Transform.translate(
                                          offset: Offset(i == 0 ? 0 : -8, 0),
                                          child: ClipOval(
                                              child: SizedBox(width: 30, height: 30,
                                                  child: Image.network(faceAvatars[i], width: 30, height: 30, fit: BoxFit.cover,
                                                      headers: _imgHeaders, cacheWidth: 80, cacheHeight: 80,
                                                      errorBuilder: (c, o, s) => Container(color: Colors.grey.shade300))))),

                                    const SizedBox(width: 8),
                                    Text('等 $memberCount 名成员', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                  ]),
                                ],
                                if (chair.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text('负责人：$chair', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                ],
                              ]))),
                      const SizedBox(height: 10),
                      // stats row
                      Row(children: [
                        _stat(activeNum, '活力值'),
                        _stat(memberCount, '成员'),
                        _stat('${_gallery.length}', '相册'),
                        _stat('${_news.length}', '动态'),
                      ]),
                      const SizedBox(height: 10),
                      // gallery grid
                      if (_gallery.isNotEmpty) ...[
                        _sectionTitle('相册', onMore: _openGallery),
                        GridView.count(
                            crossAxisCount: 3,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 6,
                            crossAxisSpacing: 6,
                            childAspectRatio: 1,
                            children: [
                              for (final g in _gallery) 
                                _galleryTile(g),
                            ]),
                        const SizedBox(height: 10),
                      ],
                      // news
                      if (_news.isNotEmpty) ...[
                        _sectionTitle('部落动态', onMore: _openNews),
                        for (final n in _news) 
                          _newsTile(n),
                      ],
                      // members
                      if (_members.isNotEmpty) ...[
                        _sectionTitle('成员（前 ${_members.length}）', onMore: _openMembers),
                        for (final mem in _members) 
                          _memberTile(mem),
                      ],
                    ],
                  ),
                ),
      bottomNavigationBar: _bottomBar(),
    );
  }

  void _openGallery() => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TribeGalleryPage(tribeId: widget.id)));

  void _openNews() => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TribeNewsPage(tribeId: widget.id)));

  void _openMembers() => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TribeMemberPage(tribeId: widget.id)));

  Widget _stat(String v, String label) {
    return Expanded(
        child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(10)),
            child: Column(children: [
              Text(v, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ])));
  }

  Widget _sectionTitle(String t, {VoidCallback? onMore}) {
    return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Row(children: [
          Container(width: 3, height: 14, color: Colors.blue, margin: const EdgeInsets.only(right: 6)),
          Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const Spacer(),
          if (onMore != null)
            InkWell(
              onTap: onMore,
              child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(children: [
                    Text('全部', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    Icon(Icons.chevron_right, size: 14, color: Colors.grey),
                  ])),
            ),
        ]));
  }

  Widget _galleryTile(Map<String, dynamic> g) {
    // server returns picUrl for gallery items (verified live); keep the rest
    // as defensive fallbacks
    final url = (g['picUrl'] ?? g['url'] ?? g['path'] ?? g['fileUrl'] ?? g['file_url'] ?? g['pic'] ?? '').toString();
    return LayoutBuilder(builder: (context, c) {
      // explicit dimensions — grid cells must not rely on implicit
      // constraints (async images + shrinkWrap grid made tiles go gray)
      final size = c.maxWidth.isFinite ? c.maxWidth : c.maxHeight;
      return GestureDetector(
          onTap: () {
            if (url.isNotEmpty) {
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => _FullImage(url: url)));
            }
          },
          child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                  width: size,
                  height: size,
                  child: Image.network(_img(url, w: 400, h: 400),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      headers: _imgHeaders,
                      cacheWidth: 400,
                      cacheHeight: 400,
                      loadingBuilder: (context, child, progress) =>
                          progress == null
                              ? child
                              : Container(color: Colors.grey.shade100),
                      errorBuilder: (context, error, stack) => Container(
                          color: Colors.grey.shade200,
                          child: Icon(Icons.broken_image,
                              color: Colors.grey.shade400))))));
    });
  }

  Widget _newsTile(Map<String, dynamic> n) {
    final title = (n['title'] ?? '').toString();
    final content = (n['content'] ?? '').toString();
    final time = (n['createdAt'] ?? n['ctime'] ?? '').toString();
    final pics = (n['pics'] is List) ? (n['pics'] as List).map((e) => e.toString()).toList() : <String>[];
    return Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        elevation: 0,
        color: Colors.grey.shade50,
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title.isNotEmpty) Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              if (content.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(content.length > 80 ? content.substring(0, 80) + '…' : content,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.35)),
              ],
              if (pics.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(height: 110, child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemCount: pics.length,
                    itemBuilder: (_, i) => ClipRRect(borderRadius: BorderRadius.circular(6),
                        child: Image.network(_img(pics[i], w: 300, h: 220), fit: BoxFit.cover, width: 200, height: 150,
                            headers: _TribeDetailPageState._imgHeaders, cacheWidth: 300, cacheHeight: 220,
                            errorBuilder: (c, o, s) => Container(width: 200, height: 150, color: Colors.grey.shade200))))),
              ],
              if (time.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(time, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
              ],
            ])));
  }

  Widget _memberTile(Map<String, dynamic> mem) {
    final logo = (mem['logo'] ?? '').toString();
    final name = (mem['realname'] ?? mem['username'] ?? '').toString();
    final year = (mem['year'] ?? '').toString();
    final levelName = (mem['levelName'] ?? '').toString();
    return Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(8)),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              ClipOval(child: SizedBox(width: 36, height: 36,
                  child: Image.network(logo, width: 36, height: 36, fit: BoxFit.cover,
                      headers: _TribeDetailPageState._imgHeaders, cacheWidth: 100, cacheHeight: 100,
                      errorBuilder: (c, o, s) => Container(color: Colors.grey.shade300, child: const Icon(Icons.person, size: 20, color: Colors.white))))),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                if (year.isNotEmpty || levelName.isNotEmpty)
                  Text([year, levelName].where((e) => e.isNotEmpty).join(' · '),
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              ])),
            ])));
  }

  Widget _bottomBar() {
    Widget btn;
    if (_joinInfo != null) {
      // has an application (or membership record) -> show cancel
      btn = SizedBox(height: 44, child: OutlinedButton(
          onPressed: _joining ? null : _cancelJoin,
          child: const Text('取消申请')));
    } else if (_joinStatus == 3) {
      // member
      btn = Row(children: [
        Expanded(child: SizedBox(height: 44, child: ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade400),
            onPressed: _joining ? null : _exit, child: const Text('退出部落')))),
      ]);
    } else {
      btn = SizedBox(height: 44, child: ElevatedButton(
          onPressed: _joining ? null : _join,
          child: _joining
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('申请加入')));
    }
    return SafeArea(
        child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
            decoration: BoxDecoration(color: kSurface, border: Border(top: BorderSide(color: Colors.grey, width: 0.5))),
            child: Row(children: [
              IconButton(
                  tooltip: '部门',
                  icon: const Icon(Icons.account_tree_outlined, size: 20),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => TribeDepartPage(tribeId: widget.id)))),
              IconButton(
                  tooltip: '公告',
                  icon: const Icon(Icons.campaign_outlined, size: 20),
                  onPressed: _openNews),
              const SizedBox(width: 4),
              Expanded(child: btn),
            ])));
  }
}

/// Full-screen image viewer.
class _FullImage extends StatelessWidget {
  const _FullImage({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('图片')),
      body: InteractiveViewer(
          maxScale: 4,
          child: Center(child: Image.network(url, fit: BoxFit.contain,
              headers: _TribeDetailPageState._imgHeaders,
              loadingBuilder: (c, child, p) => p == null ? child : const Center(child: CircularProgressIndicator()),
              errorBuilder: (c, o, s) => const Icon(Icons.broken_image, color: Colors.white, size: 60)))),
    );
  }
}


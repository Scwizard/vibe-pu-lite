import 'dart:convert';

import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity.dart';
import 'lib_web.dart';
import 'ui_qr.dart';
import 'ui_scan.dart';
import 'ui_campus.dart';
import 'ui_tribe.dart';
import 'ui_calendar.dart';
import 'ui_news.dart';
import 'ui_apply.dart';
import 'ui_survey.dart';
import 'ui_nation_event.dart';
import 'lib_appearance.dart';

/// 第二课堂 home: search + scan, quick-entry row, filter chips, paginated feed.
class SecondClassPage extends StatefulWidget {
  final VoidCallback? onOpenCampus;
  const SecondClassPage({super.key, this.onOpenCampus});

  @override
  State<SecondClassPage> createState() => _SecondClassPageState();
}

class _SecondClassPageState extends State<SecondClassPage> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
  int _total = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _err;
  int _gen = 0;
  final _scroll = ScrollController();

  void _onScroll() {
    if (_hasMore &&
        !_loading &&
        _scroll.hasClients &&
        _scroll.position.pixels >=
            _scroll.position.maxScrollExtent - 400) {
      _load(false);
    }
  }

  // filter tree: node {key,name,infoList:[{id,name}]}
  List<Map<String, dynamic>> _tree = [];
  Map<String, dynamic> _sel = {};
  List<List<dynamic>> _live = _entries;

  // [name, fallback icon, url, server icon url] - initial (offline)
  // list; _refreshEntries replaces it with the server-driven list, whose web
  // URLs point at the MOBILE build (mobile.pocketuni.net) exactly like the
  // official app. type 1 (native in the official app) falls back to the old
  // class-web route via _fallbackUrl.
  static const _entries = [
    ['学分认定', Icons.credit_card, 'https://mobile.pocketuni.net/applyNew/#/', ''],
    ['二课部落', Icons.groups, 'https://class.pocketuni.net/#/tribe', ''],
    ['校园生活', Icons.school, 'https://class.pocketuni.net/#/service', ''],
    ['活动案例', Icons.auto_stories, 'https://mobile.pocketuni.net/activity/#/event', ''],
    ['活动日历', Icons.calendar_month, 'https://class.pocketuni.net/#/activity', ''],
    ['青年资讯', Icons.newspaper, 'https://mobile.pocketuni.net/general/#/news/list', ''],
    ['问卷调查', Icons.poll, 'https://mobile.pocketuni.net/applyNew/#/questionnaire', ''],
  ];

  static const _fallbackUrl = {
    'apply': 'https://mobile.pocketuni.net/applyNew/#/',
    'pu_organization': 'https://class.pocketuni.net/#/tribe',
    'CampusLife': 'https://class.pocketuni.net/#/service',
    'nationwide_activity': 'https://mobile.pocketuni.net/activity/#/event',
    'eventCalendar': 'https://class.pocketuni.net/#/activity',
    'youthnews': 'https://mobile.pocketuni.net/general/#/news/list',
  };

  /// Server-driven entries (official HomeLutFrag call). type 2 = web page,
  /// the server already serves the mobile-domain URL; type 1 = native page in
  /// the official app, kept as its old class-web route as a fallback.
  Future<void> _refreshEntries() async {
    await Api.fetchAllEntry();
    final es = Api.s.entries;
    if (es.isEmpty || !mounted) return;
    final List<List<dynamic>> live = [];
    for (final m in es) {
      final name = (m['name'] ?? '').toString();
      if (name.isEmpty) continue;
      final code = (m['code'] ?? '').toString();
      final ico = (m['ico'] ?? '').toString();
      final type = (m['type'] ?? '').toString();
      var url = (m['url'] ?? '').toString();
      if (type != '2' || url.isEmpty) url = _fallbackUrl[code] ?? '';
      if (url.isEmpty) continue;
      live.add([name, _iconFor(name), url, ico]);
    }
    if (live.isNotEmpty && mounted) {
      setState(() => _live = live);
    }
  }

  static IconData _iconFor(String name) {
    switch (name) {
      case '学分认定':
        return Icons.credit_card;
      case '二课部落':
        return Icons.groups;
      case '校园生活':
        return Icons.school;
      case '活动案例':
        return Icons.auto_stories;
      case '活动日历':
        return Icons.calendar_month;
      case '青年资讯':
        return Icons.newspaper;
      case '问卷调查':
        return Icons.poll;
      default:
        return Icons.web;
    }
  }

  /// Open a web entry. Class web: pre-seed localStorage('user') (mirrors
  /// the official pinia persist), then load the route. The web router guard
  /// self-authenticates via the Android bridge (getNewToken/getSid) and its
  /// own getCurrentInfo, so no app-side auth check is done here: the 401
  /// snackbar must not fire before the web has had a chance to log in.
  Future<void> _openEntry(List<dynamic> e) async {
    final url = (e[2] as String);
    // sid for the web: in-memory goId, falling back to the selected school's
    // go id — never empty, or the web boots with sid 0 and 401s.
    final webSid = Api.s.goId.isNotEmpty ? Api.s.goId : Api.s.schoolGoId;
    if (url.contains('class.pocketuni.net')) {
      if (Api.s.lutToken.isEmpty) return;
      String? seed;
      try {
        final info = await Api.infocurrQuiet() ?? <String, dynamic>{};
        final seedMap = <String, dynamic>{
          'oldInfo': <String, dynamic>{},
          'userInfo': <String, dynamic>{...info, 'isInit': 1},
          // string on purpose: the web router guard compares the stored sid
          // against Android.getSid() (a string); a number would never match
          // and force a re-login (getCurrentInfo) on every navigation.
          // goId = the login response's school sid — the exact value the
          // native LUT headers (which are known-good) authenticate with.
          'sid': webSid,
          'token': Api.s.lutToken,
          'scorePuType': 0,
          'schoolList': <dynamic>[],
          'schoolInfo': null,
          'modules': <dynamic>[],
          'schoolYear': null,
        };
        seed = jsonEncode(jsonEncode(seedMap));
      } catch (_) {
        // seed is best-effort; the bridge still self-auths the web
      }
      await PuWeb.open(url, e[0].toString(),
          seed: seed,
          token: Api.s.lutToken,
          sid: webSid);
    } else {
      await PuWeb.open(url, e[0].toString(),
          token: Api.s.lutToken,
          sid: webSid);
    }
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load(true);
    _loadTree();
    _refreshEntries();
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadTree() async {
    try {
      final t = await Api.eventFilterTree();
      if (mounted) setState(() => _tree = t);
    } catch (_) {}
  }

  Future<void> _load(bool first) async {
    if (_loading) return;
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _err = null;
    });
    final page = first ? 1 : _page + 1;
    try {
      final filters = <String, dynamic>{};
      _sel.forEach((k, v) {
        if (v != null) filters[k] = v;
      });
      final d = await Api.activityList(
          page: page,
          limit: 20,
          title: _search.text.trim(),
          filters: filters);
      final list = <Map<String, dynamic>>[];
      final raw = (d['list'] as List?) ?? const [];
      for (final e in raw) {
        if (e is Map) list.add(Map<String, dynamic>.from(e));
      }
      final pg = (d['pageInfo'] as Map?) ?? const {};
      if (mounted && gen == _gen) {
        setState(() {
          _items = first ? list : <Map<String, dynamic>>[..._items, ...list];
          _page = page;
          _total = int.tryParse((pg['count'] ?? '').toString()) ?? 0;
          _hasMore = _items.length < _total;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted && gen == _gen) {
        setState(() {
          _err = e.toString();
          _loading = false;
        });
      }
    }
  }

  Color _statusColor(String s) {
    if (s.contains('未开始')) return Colors.blue;
    if (s.contains('进行中')) return Colors.green;
    if (s.contains('已结束')) return Colors.grey;
    return Colors.orange;
  }

  Widget _item(Map<String, dynamic> e) {
    final name = (e['name'] ?? '').toString();
    final statusName = (e['statusName'] ?? '').toString();
    final start = (e['startTime'] ?? '').toString();
    final join = (e['joinUserCount'] ?? '0').toString();
    final allow = (e['allowUserCount'] ?? '').toString();
    final credit = (e['credit'] ?? '').toString();
    final bean = (e['puAmount'] ?? '').toString();
    final logo = (e['logo'] ?? '').toString();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _detail(e),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                    width: 72,
                    height: 72,
                    child: logo.isNotEmpty
                        ? Image.network(logo,
                            fit: BoxFit.cover,
                            errorBuilder: (c, o, s) => Container(
                                color: Colors.blueGrey.shade100,
                                child: const Icon(Icons.event,
                                    size: 30)))
                        : Container(
                            color: Colors.blueGrey.shade100,
                            child: const Icon(Icons.event, size: 30))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Row(children: [
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                              color: _statusColor(statusName).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(4)),
                          child: Text(statusName.isEmpty ? '未知状态' : statusName,
                              style: TextStyle(
                                  fontSize: 11,
                                  color: _statusColor(statusName)))),
                      const SizedBox(width: 8),
                      Text('参与 ' + join + (allow.isNotEmpty ? '/' + allow : ''),
                          style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ]),
                    const SizedBox(height: 6),
                    Text(start.length > 10 ? start.substring(0, 16) : start,
                        style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    if (credit.isNotEmpty || bean.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                              [if (credit.isNotEmpty) '学分 ' + credit, if (bean.isNotEmpty) '银豆 ' + bean].join('   '),
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.deepOrange))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _detail(Map<String, dynamic> e) {
    final id = int.tryParse((e['id'] ?? '').toString());
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ActivityDetailPage(id: id)));
  }

  Widget _chip(String label, bool on, VoidCallback tap) {
    return GestureDetector(
      onTap: tap,
      child: Container(
        height: 32,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
            color: on ? kPrimary : kSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: on ? kPrimary : Colors.grey.shade300)),
        child: Text(label,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12, height: 1.1,
                color: on ? Colors.white : Colors.black87)),
      ),
    );
  }

  void _openFilter() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              maxChildSize: 0.9,
              minChildSize: 0.4,
              builder: (c, sc) => _FilterSheet(
                  tree: _tree,
                  sel: _sel,
                  onApply: (m) {
                    setState(() {
                      _sel = m;
                    });
                    _load(true);
                  },
                  onClear: () {
                    setState(() => _sel = {});
                    _load(true);
                  },
                  onDone: () => Navigator.of(context).pop()),
            ));
  }

  int _selCount() {
    var n = 0;
    for (final v in _sel.values) {
      if (v == null) continue;
      n += v is List ? v.length : 1;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
        bottom: false,
        child: Column(
      children: [
        // top row: search + scan + QR
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                onSubmitted: (_) => _load(true),
                decoration: InputDecoration(
                  hintText: '搜索活动',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: IconButton(
                      icon: const Icon(Icons.send, size: 18),
                      onPressed: () => _load(true)),
                  isDense: true,
                  filled: true,
                  fillColor: kSurface,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none)),
              ),
            ),
            const SizedBox(width: 8),
            _roundBtn(Icons.qr_code_scanner, () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ScanPage()))),
            _roundBtn(Icons.qr_code,
                () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const QrPage()))),
          ]),
        ),
        // missing legacy oauth pair -> banner image data will 401; the pair
        // is only captured at login, so the user must re-login once.
        if (Api.s.loggedIn && Api.s.oauthToken.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFEF6C00))),
              child: const Row(children: [
                Icon(Icons.warning_amber_rounded, size: 16,
                    color: Color(0xFFEF6C00)),
                SizedBox(width: 6),
                Expanded(
                    child: Text(
                        '图片数据缺失：当前登录缺少旧版授权，请退出登录后重新登录一次',
                        style: TextStyle(fontSize: 12, color: Color(0xFFE65100)))),
              ]),
            ),
          ),
        // quick entry row —— 条目少时整行居中；条目多（不同学校数量不一样）
        // 时横向滚动。以前固定从左边开始排，只有 4 个时右边空一大块很难看。
        SizedBox(
          height: 84,
          child: LayoutBuilder(builder: (ctx, cons) {
            const itemW = 76.0, gap = 8.0;
            final n = _live.length;
            final total = n * itemW + (n > 1 ? (n - 1) * gap : 0);
            final pad = total + 24 <= cons.maxWidth
                ? (cons.maxWidth - total) / 2
                : 12.0;
            return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: pad),
            itemCount: _live.length,
            separatorBuilder: (c, i) => const SizedBox(width: 8),
            itemBuilder: (c, i) {
              final e = _live[i];
              return GestureDetector(
                onTap: () {
                  // Official native-only entries (reverse-engineered from the
                  // official APK dispatch) open native screens instead of web.
                  final nm = e[0].toString();
                  if (nm == '校园生活') {
                    if (widget.onOpenCampus != null) {
                      widget.onOpenCampus!();
                    } else {
                      Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const CampusLifePage()));
                    }
                  } else if (nm == '二课部落') {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const FindTribePage()));
                  } else if (nm == '活动日历') {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const ActivityCalendarPage()));
                  } else if (nm == '青年资讯') {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const YouthNewsPage()));
                  } else if (nm == '问卷调查') {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const SurveyPage()));
                  } else if (nm == '活动案例') {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const NationEventPage()));
                  } else {
                    _openEntry(e);
                  }
                },
                child: Container(
                  width: 76,
                  decoration: BoxDecoration(
                      color: kSurface,
                      borderRadius: BorderRadius.circular(12)),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        (e[3].toString().isNotEmpty
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(7),
                                    child: Image.network(
                                        e[3].toString(),
                                        width: 30,
                                        height: 30,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            Icon(e[1] as IconData, size: 26,
                                                color: kPrimary)))
                                : Icon(e[1] as IconData, size: 26,
                                    color: kPrimary)),
                        const SizedBox(height: 6),
                        Text(e[0].toString(),
                            style: const TextStyle(fontSize: 11)),
                      ]),
                ),
              );
            },
          );
          }),
        ),
        // filter chip row —— 外层高度 38 而 chip 内边距是 6+6，ListView 会把
        // 子项拉满高度，文字默认贴顶。这里把每个 chip 都包进 Center，
        // 并去掉多余的手工间距（改由 separator 控制），垂直方向就居中了。
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: 1 + _tree.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (c, i) {
              final Widget chip;
              if (i == 0) {
                chip = _chip(
                    '筛选' +
                        (_selCount() > 0
                            ? '(' + _selCount().toString() + ')'
                            : ''),
                    false,
                    _openFilter);
              } else {
                final n = _tree[i - 1];
                chip = _chip((n['name'] ?? '').toString(),
                    _sel.containsKey(n['key'] as String), _openFilter);
              }
              return Center(child: chip);
            },
          ),
        ),
        const Divider(height: 1),
        if (_err != null && _items.isEmpty)
          Expanded(
              child: Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_err!,
                                style: const TextStyle(
                                    color: Colors.red, fontSize: 13)),
                            const SizedBox(height: 12),
                            ElevatedButton(
                                onPressed: () => _load(true),
                                child: const Text('重试')),
                          ]))))
          else
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(true),
              child: _items.isEmpty && _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _items.length + (_hasMore ? 1 : 0),
                      itemBuilder: (c, i) {
                        if (i >= _items.length) {
                          return Padding(
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                  child: _loading
                                      ? const CircularProgressIndicator()
                                      : const Text('没有更多了',
                                          style: TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12))));
                        }
                        return _item(_items[i]);
                      },
                    ),
            ),
          ),
        const SizedBox(height: 4),
      ],
      ),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback tap) {
    return GestureDetector(
      onTap: tap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
            color: kSurface, shape: BoxShape.circle),
        child: Icon(icon, size: 20),
      ),
    );
  }
}


/// Filter sheet — flat sections (one scroll, chips per group, single-select per group)
class _FilterSheet extends StatefulWidget {
  final List<Map<String, dynamic>> tree;
  final Map<String, dynamic> sel;
  final void Function(Map<String, dynamic>) onApply;
  final void Function() onClear;
  final void Function() onDone;
  const _FilterSheet(
      {required this.tree,
      required this.sel,
      required this.onApply,
      required this.onClear,
      required this.onDone});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late Map<String, dynamic> _sel;

  @override
  void initState() {
    super.initState();
    _sel = Map<String, dynamic>.of(widget.sel);
  }

  // Official (FilterDialog): single-select keys send a scalar, the rest
  // (categorys/oids/cids/allowYears/isAudit) send arrays of ids.
  static const _singleKeys = {'status', 'sort', 'isHub'};

  void _toggle(String key, dynamic rawId) {
    final id = rawId is int ? rawId : int.tryParse(rawId.toString());
    if (id == null) return;
    setState(() {
      if (_singleKeys.contains(key)) {
        if (_sel[key] == id) {
          _sel.remove(key);
        } else {
          _sel[key] = id;
        }
      } else {
        final list = _sel[key] is List
            ? List<int>.from(_sel[key] as List)
            : <int>[];
        if (list.contains(id)) {
          list.remove(id);
        } else {
          list.add(id);
        }
        if (list.isEmpty) {
          _sel.remove(key);
        } else {
          _sel[key] = list;
        }
      }
    });
  }

  bool _selected(String key, dynamic rawId) {
    final id = rawId is int ? rawId : int.tryParse(rawId.toString());
    if (id == null) return false;
    final v = _sel[key];
    if (_singleKeys.contains(key)) return v == id;
    return v is List && v.contains(id);
  }

  Widget _chip(String label, bool on, VoidCallback tap) {
    return GestureDetector(
      onTap: tap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        margin: const EdgeInsets.only(right: 8, bottom: 8),
        decoration: BoxDecoration(
            color: on ? kPrimary : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: on ? kPrimary : Colors.grey.shade300)),
        child: Text(label,
            style: TextStyle(
                fontSize: 13, color: on ? Colors.white : Colors.black87)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tree.isEmpty) {
      return const Padding(
          padding: EdgeInsets.all(32), child: Text('暂无筛选配置'));
    }
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Row(children: [
            const Text('筛选',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const Spacer(),
            TextButton(
                onPressed: () =>
                    setState(() => _sel = <String, dynamic>{}),
                child: const Text('清空')),
            TextButton(
                onPressed: () {
                  widget.onApply(_sel);
                  widget.onDone();
                },
                child: const Text('确定')),
          ])),
      const Divider(height: 1),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (final node in widget.tree)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text((node['name'] ?? '').toString(),
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Builder(builder: (c) {
                        final key = (node['key'] ?? '').toString();
                        final opts = (node['infoList'] as List?) ?? const [];
                        if (opts.isEmpty) {
                          return const Text('暂无选项',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey));
                        }
                        return Wrap(
                          spacing: 8,
                          runSpacing: 0,
                          children: [
                            for (final o in opts)
                              _chip(
                                  (o['name'] ?? '').toString(),
                                  _selected(key, o['id']),
                                  () => _toggle(key, o['id'])),
                          ],
                        );
                      }),
                    ]),
              ),
          ],
        ),
      ),
    ]);
  }
}

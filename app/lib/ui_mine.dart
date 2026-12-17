import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'lib_api.dart';
import 'ui_calendar.dart';
import 'ui_collect.dart';
import 'ui_login.dart';
import 'ui_manage.dart';
import 'ui_notice.dart';
import 'ui_scan.dart';
import 'ui_my_activity.dart';
import 'ui_my_evaluate.dart';
import 'ui_pending.dart';
import 'ui_profile.dart';
import 'ui_qr.dart';
import 'ui_settings.dart';
import 'ui_tribe.dart';
import 'ui_tribe_mine.dart';
import 'lib_appearance.dart';

class MinePage extends StatefulWidget {
  const MinePage({super.key});

  @override
  State<MinePage> createState() => _MinePageState();
}

class _MinePageState extends State<MinePage> {
  Map<String, dynamic> _info = const {};
  int _signIn = 0;
  int _signOut = 0;
  int _evaluate = 0;
  int _unread = 0;
  bool _loading = true;
  // 签到员 / 管理：可扫码签到的活动 + 我管理的活动（首页展示前几条）
  List<Map<String, dynamic>> _canSign = const [];
  List<Map<String, dynamic>> _managed = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // 签到员数据单独拉，失败不影响主面板
    Api.canSignList().then((l) {
      if (mounted) setState(() => _canSign = l);
    });
    Api.myManageEvents(type: 0).then((r) {
      if (!mounted) return;
      final list = (r['list'] as List).cast<Map<String, dynamic>>();
      setState(() => _managed = list.take(3).toList());
    }, onError: (Object _) {
      // 没有管理权限时服务端返回空/报错，保持卡片空态即可
    });
    try {
      final results = await Future.wait([
        Api.pcInfo(),
        Api.todoCount('signInTodo'),
        Api.todoCount('signOutTodo'),
        Api.todoCount('evaluate'),
        NoticePage.unreadCount(),
      ]);
      if (!mounted) return;
      setState(() {
        _info = results[0] as Map<String, dynamic>;
        _signIn = results[1] as int;
        _signOut = results[2] as int;
        _evaluate = results[3] as int;
        _unread = results[4] as int;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _logout() {
    showDialog(
        context: context,
        builder: (_) => AlertDialog(
              title: const Text('退出登录'),
              content: const Text('确定要退出当前账号吗？'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消')),
                ElevatedButton(
                    onPressed: () async {
                      await Api.s.clear();
                      if (mounted) {
                        Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const LoginFlow()),
                            (r) => false);
                      }
                    },
                    child: const Text('退出')),
              ],
            ));
  }

  /// 签到员 / 管理员工作台卡片。
  /// 官方把这个入口藏在扫码页里的一个 tab，实际用起来很难找，这里常驻在
  /// 我的首页：一眼看到自己负责的活动，一键进扫码签到。
  Widget _staffCard() {
    final has = _canSign.isNotEmpty || _managed.isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE4E7EC))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: const Color(0xFF12B76A).withOpacity(0.12),
                borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.how_to_reg,
                size: 19, color: Color(0xFF12B76A)),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('签到员工作台',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  SizedBox(height: 2),
                  Text('给参与同学扫码签到 / 签退',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey)),
                ]),
          ),
          TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ScanPage())),
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8)),
            child: const Text('去扫码', style: TextStyle(fontSize: 12.5)),
          ),
        ]),
        if (has) ...[
          const SizedBox(height: 6),
          for (final a in [..._canSign, ..._managed])
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ScanPage())),
                child: Row(children: [
                  const Icon(Icons.event_available,
                      size: 14, color: Color(0xFF12B76A)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text((a['name'] ?? '活动').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5)),
                  ),
                  Text('签到',
                      style: TextStyle(
                          fontSize: 12, color: kPrimary)),
                  Icon(Icons.chevron_right,
                      size: 14, color: kPrimary),
                ]),
              ),
            ),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('当前没有你负责的签到活动；成为活动管理员/签到员后，'
                '这里会直接列出活动。',
                style: TextStyle(
                    fontSize: 11.5, color: Colors.grey, height: 1.5)),
          ),
        const SizedBox(height: 8),
        const Divider(height: 1),
        InkWell(
          onTap: () async {
            await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ManagePage()));
            _load();
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Text('我管理的活动',
                  style: TextStyle(fontSize: 12.5, color: Colors.black87)),
              Spacer(),
              Text('查看全部',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey)),
              Icon(Icons.chevron_right, size: 15, color: Colors.grey),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _statTile(String label, int value, VoidCallback tap) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Text(value.toString(),
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold, color: kPrimary)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(children: [
        Text(label, style: const TextStyle(fontSize: 14)),
        const Spacer(),
        Text(value.isEmpty ? '--' : value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = Api.s.realname.isEmpty ? Api.s.userName : Api.s.realname;
    final topPad = MediaQuery.of(context).padding.top;
    // 状态栏区域也要被主题色头部填满：AnnotatedRegion 让状态栏图标变白，
    // ListView 去掉自动的 MediaQuery 顶部 padding（否则头部从状态栏下面才开始）。
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            // header
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(20, 28 + topPad, 20, 18),
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      // 两段都用不透明色：之前往.kPrimary 里混了透明度，
                      // 壁纸会从渐变里透出来，看起来像「主题色没填满」
                      colors: [
                        kPrimary,
                        Color.lerp(kPrimary, Colors.black, 0.18)!
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight)),
              child: Row(children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white,
                  child: Api.s.avatarUrl.isNotEmpty
                      ? ClipOval(child: Image.network(Api.s.avatarUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (c, o, s) =>
                              const Icon(Icons.person, size: 34)))
                      : const Icon(Icons.person, size: 34),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name.isEmpty ? '用户' : name,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(Api.s.schoolName,
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white70)),
                  ]),
                ),
                _BellButton(
                  count: _unread,
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const NoticePage()));
                    _load();
                  },
                ),
              ]),
            ),
            // edit personal page
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Row(children: [
                const Icon(Icons.edit, size: 16, color: Colors.grey),
                const SizedBox(width: 6),
                const Text('个人主页', style: TextStyle(fontSize: 13)),
                const Spacer(),
                OutlinedButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const ProfileEditPage())),
                    child: const Text('编辑', style: TextStyle(fontSize: 12))),
              ]),
            ),
            // three todos
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                _statTile('待签到', _signIn,
                    () => _openPending('can_sign_in', '待签到活动')),
                const SizedBox(width: 8),
                _statTile('待签退', _signOut,
                    () => _openPending('can_sign_out', '待签退活动')),
                const SizedBox(width: 8),
                _statTile('待评价', _evaluate,
                    () => _openPending('can_evaluate', '待评价活动')),
              ]),
            ),
            const SizedBox(height: 12),
            // stats card
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                  color: kSurface, borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                _infoRow('实践学时', (Api.pcValue(_info, 'credit'))),
                const Divider(height: 1, indent: 20, endIndent: 20),
                _infoRow('诚信度', Api.pcValue(_info, 'cx')),
                const Divider(height: 1, indent: 20, endIndent: 20),
                _infoRow('PU银豆', Api.pcValue(_info, 'puAmount')),
              ]),
            ),
            const SizedBox(height: 12),
            // 签到员工作台 —— 把「帮人签到」从扫码页深处提到我的首页
            _staffCard(),
            // 我的服务 —— 官方 LutMineFrag 的入口区
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                  color: kSurface, borderRadius: BorderRadius.circular(12)),
              child: GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                // GridView 不写 padding 时会自动套用 MediaQuery 的顶部内边距，
                // 它嵌在页面中间，会凭空多出一截空白（上面空了些）——显式归零
                padding: EdgeInsets.zero,
                childAspectRatio: 0.95,
                children: [
                  _service(Icons.event_note_outlined, '我的活动', () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const MyActivityPage()));
                    _load();
                  }),
                  _service(Icons.star_outline, '我的收藏', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const CollectPage()));
                  }),
                  _service(Icons.rate_review_outlined, '我的评价', () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const MyEvaluatePage()));
                    _load();
                  }),
                  _service(Icons.calendar_month_outlined, '活动日历', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const ActivityCalendarPage()));
                  }),
                  _service(Icons.groups_outlined, '我的部落', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const MyTribePage()));
                  }),
                  _service(Icons.qr_code_2, '我的二维码', () {
                    Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const QrPage()));
                  }),
                  _service(Icons.forum_outlined, '部落话题', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const FindTribePage()));
                  }),
                  _service(Icons.tune, '设置', _openSettings),
                ],
              ),
            ),
            const SizedBox(height: 24),
            // logout
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton(
                  onPressed: _logout,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red)),
                  child: const Text('退出登录'),
                ),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    ),
    );
  }

  Widget _service(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 24, color: kPrimary),
        const SizedBox(height: 6),
        Text(label,
            style: const TextStyle(fontSize: 11.5, color: Colors.black87)),
      ]),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => const SettingsPage()));
  }

  void _openPending(String type, String title) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PendingListPage(type: type, title: title)));
  }
}

/// 顶栏铃铛 + 未读角标
class _BellButton extends StatelessWidget {
  const _BellButton({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      IconButton(
        onPressed: onTap,
        icon: const Icon(Icons.notifications_none, color: Colors.white),
        tooltip: '消息中心',
      ),
      if (count > 0)
        Positioned(
          right: 4,
          top: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            constraints: const BoxConstraints(minWidth: 16),
            decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white, width: 1)),
            child: Text(count > 99 ? '99+' : '$count',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: Colors.white)),
          ),
        ),
    ]);
  }
}

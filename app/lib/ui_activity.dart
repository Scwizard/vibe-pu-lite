import 'dart:async';

import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_activity_member.dart';
import 'ui_activity_notice.dart';
import 'ui_evaluate.dart';
import 'ui_profile_user.dart';
import 'ui_scan.dart';
import 'ui_sign.dart';
import 'ui_sign_qr.dart';
import 'ui_sign_result.dart';
import 'lib_appearance.dart';

/// Activity detail — official fields + member list with roles + join button.
class ActivityDetailPage extends StatefulWidget {
  final int id;
  const ActivityDetailPage({super.key, required this.id});

  @override
  State<ActivityDetailPage> createState() => _ActivityDetailPageState();
}

class _ActivityDetailPageState extends State<ActivityDetailPage>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic> _info = const {};
  List<Map<String, dynamic>> _members = [];
  int _memberPage = 0;
  bool _memberMore = false;
  bool _memberLoading = false;
  /// 我是不是这个活动的签到员 / 负责人（管理员）——只有他们能扫码给别人签到
  bool _isStaff = false;
  bool _loading = true;
  bool _joining = false;
  String? _err;
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      Map<String, dynamic> info;
      try {
        info = await Api.activityInfo(widget.id);
      } catch (_) {
        // LUT detail does not know this id (legacy event from the pending
        // lists) -> fall back to the legacy Event/event endpoint
        final e = await Api.legacyEventDetail(widget.id.toString());
        if (e.isEmpty) rethrow;
        info = _mapLegacyEvent(e);
      }
      if (!mounted) return;
      setState(() {
        _info = info;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = e.toString();
          _loading = false;
        });
      }
    }
    // anchor the join-window check to server time (avoids clock skew)
    try {
      final sec = await Api.sysTime();
      if (mounted && sec > 0) {
        setState(() => _now = DateTime.fromMillisecondsSinceEpoch(sec * 1000));
      }
    } catch (_) {}
    _loadMembers();
    _checkStaffRole();
  }

  /// 判断当前账号对这个活动有没有「签到员 / 负责人」权限。
  ///  1. 活动详情里的 iscreator（发起人）
  ///  2. apis/activity/canSignList 里包含本活动（签到员）
  ///  3. 兜底：成员列表里自己的 level 是 管理员 / 签到员 / 负责人
  Future<void> _checkStaffRole() async {
    var staff = false;
    final ic = (_info['iscreator'] ?? '').toString();
    if (ic == '1' || ic.toLowerCase() == 'true') staff = true;
    if (!staff) {
      try {
        final l = await Api.canSignList();
        staff = l.any((e) =>
            (e['id'] ?? e['activityId'] ?? '').toString() ==
            widget.id.toString());
      } catch (_) {}
    }
    if (!staff && Api.s.uid.isNotEmpty) {
      try {
        for (var p = 1; p <= 2 && !staff; p++) {
          final r = await Api.activityMembers(widget.id, page: p, limit: 50);
          for (final m in (r['list'] as List)) {
            if ((m['uid'] ?? '').toString() != Api.s.uid) continue;
            final lv = (m['level'] ?? '').toString();
            if (lv.contains('管理员') || lv.contains('签到员') || lv.contains('负责人')) {
              staff = true;
            }
          }
        }
      } catch (_) {}
    }
    if (mounted && _isStaff != staff) setState(() => _isStaff = staff);
  }

  static DateTime? _parseTime(String s) {
    if (s.isEmpty) return null;
    try {
      return DateTime.parse(s);
    } catch (_) {
      return null;
    }
  }

  /// Audit tip banner (official ActivityDetailAct tipView).
  Widget _tipCard(String title, String desc, Color color) {
    return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(0.4))),
        child: Row(children: [
          Icon(Icons.info_outline, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: color)),
                    if (desc.isNotEmpty)
                      Text(desc,
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade700)),
                  ])),
        ]));
  }

  /// Map a legacy Event (Event/event) into the LUT info shape so the same
  /// widget tree renders both.
  static Map<String, dynamic> _mapLegacyEvent(Map<String, dynamic> e) {
    String fmt(dynamic v) {
      final t = int.tryParse(v.toString()) ?? 0;
      if (t <= 0) return '';
      final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
      String two(int n) => n.toString().padLeft(2, '0');
      return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
    }

    String addr(dynamic m) {
      if (m is Map) return (m['address'] ?? '').toString();
      return '';
    }

    final status = (e['status'] ?? '').toString();
    final isSigned = (e['isSigned'] ?? 0).toString() == '1';
    final checkedOut =
        (e['checkoutFlag'] ?? '').toString() == '1' ||
            (e['isFinish'] ?? 0).toString() == '1';
    return {
      'baseInfo': {
        'name': (e['title'] ?? '').toString(),
        'statusName': status == '0'
            ? '审核中'
            : ((e['eventStatus'] ?? '').toString().isNotEmpty
                ? (e['eventStatus'] ?? '').toString()
                : '进行中'),
        'startTime': fmt(e['sTime']),
        'endTime': fmt(e['eTime']),
        'joinStartTime': fmt(e['startline']),
        'joinEndTime': fmt(e['deadline']),
        'logo': (e['cover'] ?? e['banner'] ?? e['imgurl'] ?? '').toString(),
        'address': (e['address'] ?? '').toString(),
        'signInAddress': addr(e['sign_in_status']),
        'signOutAddress': addr(e['sign_out_status']),
        'credit': (e['credit'] ?? '0').toString(),
        'allowUserCount': (e['limitCount'] ?? '0').toString(),
        'joinUserCount': (e['friendCount'] ?? '0').toString(),
        'signInUserCount': '0',
        'signOutUserCount': '0',
        'creatorName': (e['schoolName'] ?? '').toString(),
        'description': (e['description'] ?? '').toString(),
      },
      'userStatus': {
        'hasJoin': 1,
        'hasSignIn': isSigned ? 1 : 0,
        'hasSignOut': checkedOut ? 1 : 0,
      },
      'joinInfo': {'name': '已报名', 'event': null},
      'newsInfo': {'title': '', 'content': ''},
      'buttonInfo': <dynamic>[],
    };
  }

  Future<void> _loadMembers() async {
    if (_memberLoading) return;
    setState(() => _memberLoading = true);
    try {
      final page = _memberPage + 1;
      final d = await Api.activityMembers(widget.id, page: page, limit: 20);
      if (!mounted) return;
      final list = d['list'] as List<Map<String, dynamic>>;
      final pg = d['pageInfo'] as Map<String, dynamic>;
      setState(() {
        _members = <Map<String, dynamic>>[..._members, ...list];
        _memberPage = page;
        _memberMore = _members.length <
            (int.tryParse((pg['count'] ?? '0').toString()) ?? 0);
        _memberLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _memberLoading = false);
    }
  }

  String _dur(String a, String b) {
    final da = DateTime.tryParse(a);
    final db = DateTime.tryParse(b);
    if (da == null || db == null) return '';
    final m = db.difference(da).inMinutes;
    if (m <= 0) return '';
        return (m ~/ 60 > 0 ? (m ~/ 60).toString() + '小时' : '') + (m % 60 > 0 ? (m % 60).toString() + '分' : '');
  }

  String _countdown(String endStr) {
    final e = DateTime.tryParse(endStr);
    if (e == null) return '';
    final diff = e.difference(_now);
    if (diff.isNegative) return '活动已结束';
    String two(int n) => n.toString().padLeft(2, '0');
    final d = diff.inDays;
    return '${d}天 ${two(diff.inHours % 24)}:${two(diff.inMinutes % 60)}:${two(diff.inSeconds % 60)}';
  }

  Future<void> _openEvaluate() async {
    final base = (_info['baseInfo'] as Map?)?.cast<String, dynamic>() ?? const {};
    final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
            builder: (_) => EvaluatePage(
                activityId: widget.id,
                title: (base['name'] ?? '').toString(),
                cover: (base['logo'] ?? '').toString())));
    if (ok == true && mounted) _load();
  }

  Future<void> _join() async {
    if (_joining) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('报名活动'),
              content: Text('确定要报名「' +
                      (((_info['baseInfo'] as Map?)?['name'] ?? '').toString()) +
                      '」吗？'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(c).pop(false),
                    child: const Text('取消')),
                TextButton(
                    onPressed: () => Navigator.of(c).pop(true),
                    child: const Text('确定')),
              ],
            ));
    if (ok != true) return;
    setState(() => _joining = true);
    try {
      await Api.activityJoin(widget.id);
      if (!mounted) return;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('报名成功')));
      }
    } catch (e) {
      final raw = e.toString().replaceFirst('Exception: ', '');
      // 官方错误码：9405 不满足报名条件；9406 需要先填报名资料
      final code = raw.split(' ').first;
      final msg = raw.contains(' ') ? raw.substring(raw.indexOf(' ') + 1) : raw;
      if (!mounted) return;
      if (code == '9406') {
        showDialog(
            context: context,
            builder: (c) => AlertDialog(
                  title: const Text('需要先填写报名资料'),
                  content: const Text('该活动要求提交报名表后才能参加，'
                      '请按主办方要求补充资料后重试。'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.of(c).pop(),
                        child: const Text('知道了')),
                  ],
                ));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('报名失败：' + (msg.isEmpty ? code : msg))));
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// 收藏按钮 —— 官方 buttonInfo[0]：event=collect 表示未收藏（点了收藏），
  /// event=cancelCollect 表示已收藏（点了取消）。
  Widget _collectBtn(Map<String, dynamic> b) {
    final collected = (b['event'] ?? '').toString() == 'cancelCollect';
    return InkWell(
      onTap: () => _toggleCollect(!collected),
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 14, 0, 14),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        height: 48,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(collected ? Icons.star : Icons.star_border,
              size: 20,
              color: collected ? Colors.amber.shade700 : Colors.grey),
          Text(collected ? '已收藏' : '收藏',
              style: TextStyle(
                  fontSize: 10,
                  color: collected ? Colors.amber.shade700 : Colors.grey)),
        ]),
      ),
    );
  }

  /// 官方 btnClick(event) 的分派：join / cancel / cancel_apply /
  /// signIn / signOut / evaluate / collect / cancelCollect
  Future<void> _onAction(String event) async {
    switch (event) {
      case 'join':
        await _join();
        break;
      case 'cancel':
        await _cancelJoin();
        break;
      case 'cancel_apply':
        await _cancelApply();
        break;
      case 'signIn':
      case 'signOut':
        if (!mounted) return;
        if (_isStaff) {
          // 签到员 / 负责人：扫码给别人签到（官方 ScanActivity 签到员模式）
          await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ScanPage()));
        } else {
          // 普通参与者：弹出自己的签到码，让签到员扫我
          await showMySignQr(
            context,
            activityName:
                ((_info['baseInfo'] as Map?)?['name'] ?? '').toString(),
            activityId: widget.id,
            signOut: event == 'signOut',
          );
        }
        if (mounted) _load();
        break;
      case 'evaluate':
        await _openEvaluate();
        break;
      case 'collect':
        await _toggleCollect(true);
        break;
      case 'cancelCollect':
        await _toggleCollect(false);
        break;
      default:
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('暂不支持该操作：' + event)));
        }
    }
  }

  /// 取消报名 —— 官方：弹「确定取消报名？」二次确认，确认后调
  /// apis/activity/cancel。服务端把 event 置空时按钮本来就是灰的，
  /// 所以只要点了就一定可以取消。
  Future<void> _cancelJoin() async {
    if (_joining) return;
    final rule = (() {
      final js = (_info['joinStatus'] as Map?)?.cast<String, dynamic>();
      return (js?['ruleName'] ?? '').toString();
    })();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('确定取消报名？'),
              content: Text(
                  ((_info['baseInfo'] as Map?)?['name'] ?? '该活动').toString() +
                      '\n\n取消后名额会释放，需要重新报名。' +
                      (rule.isEmpty ? '' : '\n\n取消规则：' + rule)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(c).pop(false),
                    child: const Text('再想想')),
                TextButton(
                    onPressed: () => Navigator.of(c).pop(true),
                    child: const Text('确定取消',
                        style: TextStyle(color: Colors.red))),
              ],
            ));
    if (ok != true) return;
    setState(() => _joining = true);
    try {
      final msg = await Api.activityCancel(widget.id);
      if (!mounted) return;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// 取消待审核的申请（官方 showCancelApplyDialog：必须填理由）
  Future<void> _cancelApply() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('取消报名申请'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('请填写取消原因', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                TextField(
                  controller: ctrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: '例如：时间冲突',
                      isDense: true),
                  style: const TextStyle(fontSize: 13),
                ),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(c).pop(false),
                    child: const Text('返回')),
                TextButton(
                    onPressed: () => Navigator.of(c).pop(true),
                    child:
                        const Text('确定', style: TextStyle(color: Colors.red))),
              ],
            ));
    if (ok != true) return;
    setState(() => _joining = true);
    try {
      final msg = await Api.activityCancelApply(widget.id,
          reason: ctrl.text.trim());
      if (!mounted) return;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _toggleCollect(bool add) async {
    try {
      if (add) {
        await Api.collectAdd(widget.id);
      } else {
        await Api.collectDel(widget.id);
      }
      if (!mounted) return;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(add ? '已收藏' : '已取消收藏')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 84,
            child: Text(label,
                style: const TextStyle(fontSize: 13, color: Colors.grey))),
        Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.ellipsis)),
      ]),
    );
  }

  Color _badgeColor(String level) {
    if (level.contains('管理员')) return const Color(0xFFD32F2F);
    if (level.contains('签到员')) return const Color(0xFFF57C00);
    return const Color(0xFF607D8B);
  }

  Color _signColor(String s) {
    if (s.contains('已签到') && !s.contains('已签退')) return Colors.green;
    if (s.contains('已签退')) return Colors.blue;
    return Colors.grey;
  }

  @override
  Widget build(BuildContext context) {
    final base = (_info['baseInfo'] as Map?)?.cast<String, dynamic>() ?? const {};
    final userStatus =
        (_info['userStatus'] as Map?)?.cast<String, dynamic>() ?? const {};
    final joinInfo =
        (_info['joinInfo'] as Map?)?.cast<String, dynamic>() ?? const {};
    final news = (_info['newsInfo'] as Map?)?.cast<String, dynamic>() ?? const {};
    final name = (base['name'] ?? '').toString();
    final statusName = (base['statusName'] ?? '').toString();
    final start = (base['startTime'] ?? '').toString();
    final end = (base['endTime'] ?? '').toString();
    final joinStart = (base['joinStartTime'] ?? '').toString();
    final joinEnd = (base['joinEndTime'] ?? '').toString();
    final hasJoin = (userStatus['hasJoin'] ?? 0).toString() == '1';
    final hasSignIn = (userStatus['hasSignIn'] ?? 0).toString() == '1';
    final hasSignOut = (userStatus['hasSignOut'] ?? 0).toString() == '1';
    final joinName = (joinInfo['name'] ?? '报名').toString();
    // official audit state (ActivityDetailAct.setJoinStatus):
    // joinStatus 0=none, 1=报名审核中, 2=报名成功, 3=签到流程不可取消;
    // joinType==2 means the activity requires an audit before joining.
    final jsRaw = (_info['joinStatus'] as Map?)?.cast<String, dynamic>() ?? const {};
    final js = int.tryParse((jsRaw['joinStatus'] ?? '0').toString()) ?? 0;
    final ruleName = (jsRaw['ruleName'] ?? '').toString();
    final needAudit = (base['joinType'] ?? '0').toString() == '2';
    // 待评价 — the server drives it: buttonInfo contains {event: 'evaluate'}
    // exactly when joined + signed in + signed out + not yet reviewed
    // (verified live across 10 events). Official label: 评价.
    final canEvaluate = (_info['buttonInfo'] is List) &&
        ((_info['buttonInfo'] as List).any(
            (b) => b is Map && (b['event'] ?? '').toString() == 'evaluate'));

    // ---- 官方 setActionBtn：底部按钮完全由服务端 buttonInfo 驱动 ----
    // buttonInfo[0] = 收藏（event: collect / cancelCollect）
    // buttonInfo[1] = 主操作：name 由服务端给（已报名/取消报名/我要报名/
    //                 评价/签到/签退…），event 为空表示置灰不可点。
    final bi = (_info['buttonInfo'] as List?) ?? const [];
    Map<String, dynamic>? collectBtn;
    Map<String, dynamic>? actionBtn;
    for (final b in bi) {
      if (b is! Map) continue;
      final m = b.cast<String, dynamic>();
      final ev = (m['event'] ?? '').toString();
      if (ev == 'collect' || ev == 'cancelCollect') {
        collectBtn ??= m;
      } else {
        actionBtn ??= m;
      }
    }

    Widget bottomBtn;
    if (actionBtn != null) {
      final ev = (actionBtn['event'] ?? '').toString();
      final label = (actionBtn['name'] ?? '').toString().isEmpty
          ? '暂不可操作'
          : (actionBtn['name'] ?? '').toString();
      if (ev.isEmpty) {
        bottomBtn = Container(
          margin: const EdgeInsets.all(14),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(10)),
          child: Text(label,
              style: const TextStyle(color: Colors.grey, fontSize: 15)),
        );
      } else {
        bottomBtn = Container(
          margin: const EdgeInsets.all(14),
          height: 48,
          child: ElevatedButton(
              onPressed: _joining ? null : () => _onAction(ev),
              child: _joining
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(label, style: const TextStyle(fontSize: 15))),
        );
      }
    } else if (hasJoin) {
      bottomBtn = Container(
        margin: const EdgeInsets.all(14),
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            border: Border.all(color: Colors.green),
            borderRadius: BorderRadius.circular(10),
            color: Colors.green.withOpacity(0.06)),
        child: Text(js == 1
            ? '已报名 · 审核中'
            : (js == 3
                ? '已报名 · 签到流程中'
                : (hasSignOut
                    ? '已报名 · 已签退'
                    : (hasSignIn ? '已报名 · 已签到' : '已报名'))),
                style: const TextStyle(color: Colors.green, fontSize: 15)),
      );
    } else if (joinInfo['event'] == 'join') {
      // official button name (e.g. 我要参赛) is overridden to 我要报名;
      // clickable only inside the join window (joinStartTime~joinEndTime)
      // and while seats remain.
      final startD = _parseTime(joinStart);
      final endD = _parseTime(joinEnd);
      final allowCt = int.tryParse((base['allowUserCount'] ?? '0').toString()) ?? 0;
      final joinCt = int.tryParse((base['joinUserCount'] ?? '0').toString()) ?? 0;
      String label = '我要报名';
      var enabled = true;
      if (startD != null && _now.isBefore(startD)) {
        label = '报名未开始';
        enabled = false;
      } else if (endD != null && _now.isAfter(endD)) {
        label = '报名已结束';
        enabled = false;
      } else if (allowCt > 0 && joinCt >= allowCt) {
        label = '名额已满';
        enabled = false;
      }
      if (!enabled) {
        bottomBtn = Container(
          margin: const EdgeInsets.all(14),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: Colors.grey.shade200, borderRadius: BorderRadius.circular(10)),
          child: Text(label, style: const TextStyle(color: Colors.grey, fontSize: 14)),
        );
      } else {
        bottomBtn = Container(
          margin: const EdgeInsets.all(14),
          height: 48,
          child: ElevatedButton(
              onPressed: _joining ? null : _join,
              child: _joining
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('我要报名', style: TextStyle(fontSize: 15))),
        );
      }
    } else {
      bottomBtn = Container(
        margin: const EdgeInsets.all(14),
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: Colors.grey.shade200, borderRadius: BorderRadius.circular(10)),
        child: Text(((_info['buttonInfo'] is List) &&
                (_info['buttonInfo'] as List).length > 1)
            ? ((_info['buttonInfo'] as List)[1]['name'] ?? '报名未开始').toString()
            : '报名未开始',
            style: const TextStyle(color: Colors.grey, fontSize: 14)),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('活动详情')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_err!,
                            style: const TextStyle(
                                color: Colors.red, fontSize: 12)),
                        const SizedBox(height: 10),
                        ElevatedButton(
                            onPressed: _load, child: const Text('重试')),
                      ])))
              : SafeArea(
                  child: Column(children: [
                    Expanded(
                      child: ListView(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
                          children: [
                        // header
                        Card(
                            elevation: 1,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide.none),
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(children: [
                                  ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: SizedBox(
                                          width: 76,
                                          height: 76,
                                          child: Image.network(
                                              (base['logo'] ?? '').toString(),
                                              fit: BoxFit.cover,
                                              errorBuilder: (c, o, s) =>
                                                  Container(
                                                      color: Colors.blueGrey
                                                          .shade100,
                                                      child: const Icon(Icons
                                                          .event))))),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(name,
                                                maxLines: 2,
                                                overflow: TextOverflow
                                                    .ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight
                                                        .w600)),
                                            const SizedBox(height: 8),
                                            Wrap(spacing: 6, children: [
                                              if (statusName.isNotEmpty)
                                                _chipTag(statusName,
                                                    _statusColor(statusName)),
                                              if (needAudit)
                                                _chipTag('需审核', Colors.orange),
                                              if (hasJoin && js == 1)
                                                _chipTag('审核中', Colors.orange.shade700),
                                              if ((base['levelName'] ?? '')
                                                        .toString()
                                                        .isNotEmpty)
                                                _chipTag(
                                                    (base['levelName'] ?? '')
                                                        .toString(),
                                                    Colors.blueGrey),
                                              if ((base['categoryName'] ?? '')
                                                        .toString()
                                                        .isNotEmpty)
                                                _chipTag(
                                                    (base['categoryName'] ?? '')
                                                        .toString(),
                                                    Colors.teal),
                                            ]),
                                          ])),
                                ]))),
                        // audit tip (official ActivityDetailAct tipView)
                        if (hasJoin && (js == 1 || js == 3))
                          _tipCard(
                              js == 1
                                  ? '报名审核中'
                                  : '活动已进入签到流程，不可取消报名',
                              ruleName,
                              js == 1 ? Colors.orange : Colors.red),
                        const SizedBox(height: 10),
                        // countdown
                        if (end.isNotEmpty)
                          Card(
                              elevation: 1,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide.none),
                              child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(children: [
                                    Icon(Icons.timer_outlined,
                                        color: kPrimary),
                                    const SizedBox(width: 8),
                                    const Text('距离活动结束',
                                        style: TextStyle(fontSize: 13)),
                                    const Spacer(),
                                    Text(_countdown(end),
                                        style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: kPrimary)),
                                  ]))),
                        const SizedBox(height: 10),
                        // info
                        Card(
                            elevation: 1,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide.none),
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _row('活动时间',
                                          (start.isEmpty ? '—' : start) + ' ~ ' + (end.isEmpty ? '—' : end)),
                                      _row('报名时间',
                                          (joinStart.isEmpty ? '—' : joinStart) + ' ~ ' + (joinEnd.isEmpty ? '—' : joinEnd)),
                                      if (_dur(start, end).isNotEmpty)
                                        _row('活动时长', _dur(start, end)),
                                      if ((base['address'] ?? '').toString()
                                              .isNotEmpty)
                                        _row('活动地点',
                                            (base['address'] ?? '').toString()),
                                      if ((base['signInAddress'] ?? '').toString().isNotEmpty)
                                        _row('签到地点', (base['signInAddress'] ?? '').toString()),
                                      if ((base['signOutAddress'] ?? '').toString().isNotEmpty)
                                        _row('签退地点', (base['signOutAddress'] ?? '').toString()),
                                      _row('实践学时',
                                          ((base['credit'] ?? '0').toString()) + ' 学时'),
                                      _row('可报名人数',
                                          ((base['allowUserCount'] ?? '0').toString())),
                                      _row('已报名人数',
                                          ((base['joinUserCount'] ?? '0').toString())),
                                      _row('已签到/已签退',
                                          ((base['signInUserCount'] ?? '0').toString()) + ' / ' + ((base['signOutUserCount'] ?? '0').toString())),
                                      if ((base['creatorName'] ?? '')
                                                  .toString()
                                                  .isNotEmpty)
                                        _row('主办方',
                                            (base['creatorName'] ?? '').toString()),
                                    ]))),
                        const SizedBox(height: 10),
                        // 快捷入口：公告 / 签到记录 / 全部成员
                        Card(
                            elevation: 1,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide.none),
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                child: Row(children: [
                                  _quick(Icons.campaign_outlined, '活动公告', () {
                                    Navigator.of(context).push(MaterialPageRoute(
                                        builder: (_) => ActivityNoticePage(
                                            activityId: widget.id)));
                                  }),
                                  // 签到入口按角色分：
                                  //  签到员/负责人 → 扫码给别人签到
                                  //  其他人 → 弹自己的签到码（让签到员扫我）
                                  _quick(
                                      Icons.how_to_reg_outlined,
                                      _isStaff ? '扫码签到' : '签到', () {
                                    if (_isStaff) {
                                      Navigator.of(context).push(
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const ScanPage()));
                                    } else {
                                      showMySignQr(
                                        context,
                                        activityName: (base['name'] ?? '')
                                            .toString(),
                                        activityId: widget.id,
                                      );
                                    }
                                  }),
                                  _quick(Icons.fact_check_outlined, '签到记录',
                                      () {
                                    Navigator.of(context).push(MaterialPageRoute(
                                        builder: (_) => SignResultPage(
                                            activityId: widget.id)));
                                  }),
                                  _quick(Icons.groups_outlined, '全部成员', () {
                                    Navigator.of(context).push(MaterialPageRoute(
                                        builder: (_) => ActivityMemberPage(
                                            activityId: widget.id)));
                                  }),
                                ]))),
                        const SizedBox(height: 10),
                        // description
                        if ((base['description'] ?? '').toString().isNotEmpty)
                          Card(
                              elevation: 1,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide.none),
                              child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text('详情',
                                            style: TextStyle(
                                                fontSize: 14,
                                                fontWeight:
                                                    FontWeight.bold)),
                                        const SizedBox(height: 8),
                                        Text(
                                            (base['description'] ?? '')
                                                .toString(),
                                            style: const TextStyle(
                                                fontSize: 13,
                                                height: 1.4)),
                                        if ((news['title'] ?? '')
                                                    .toString()
                                                    .isNotEmpty)
                                          ...[
                                            const SizedBox(height: 12),
                                            Text((news['title'] ?? '')
                                                .toString(),
                                                style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            Text((news['content'] ?? '')
                                                .toString(),
                                                style: const TextStyle(
                                                    fontSize: 13,
                                                    height: 1.4)),
                                          ],
                                      ]))),
                        const SizedBox(height: 10),
                        // members
                        Card(
                            elevation: 1,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide.none),
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      InkWell(
                                        onTap: () {
                                          Navigator.of(context).push(
                                              MaterialPageRoute(
                                                  builder: (_) =>
                                                      ActivityMemberPage(
                                                          activityId:
                                                              widget.id)));
                                        },
                                        child: Row(children: [
                                          const Text('活动成员',
                                              style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.bold)),
                                          const Spacer(),
                                          Text(
                                              _members.length.toString(),
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey)),
                                          const SizedBox(width: 2),
                                          const Icon(Icons.chevron_right,
                                              size: 16, color: Colors.grey),
                                        ]),
                                      ),
                                      const SizedBox(height: 10),
                                      if (_members.isEmpty)
                                        const Padding(
                                            padding: EdgeInsets.all(12),
                                            child: Center(
                                                child: Text('暂无成员',
                                                    style: TextStyle(
                                                        color: Colors.grey,
                                                        fontSize: 12)))),
                                      for (final mm in _members)
                                        _memberRow(mm),
                                      if (_memberMore || _memberLoading)
                                        Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Center(
                                                child: _memberLoading
                                                    ? const SizedBox(
                                                        width: 18,
                                                        height: 18,
                                                        child: CircularProgressIndicator(
                                                            strokeWidth: 2))
                                                    : TextButton(
                                                        onPressed: _loadMembers,
                                                        child: const Text(
                                                            '加载更多成员')))),
                                    ]))),
                        const SizedBox(height: 8),
                      ]),
                    ),
                    // 底部操作栏改为 bottomNavigationBar（见下），列表不再被截断
                  ]),
                ),
      // 底栏：独立的一层，带分隔线 + 不透明底，不会和上面的详情卡片糊在一起
      bottomNavigationBar: _loading || _err != null
          ? null
          : Container(
              decoration: BoxDecoration(
                color: kSurface,
                border: Border(
                    top: BorderSide(color: Colors.grey.shade300, width: 0.5)),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 10,
                      offset: const Offset(0, -2)),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (canEvaluate)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                        child: SizedBox(
                            height: 46,
                            width: double.infinity,
                            child: ElevatedButton.icon(
                                onPressed: _openEvaluate,
                                icon: const Icon(Icons.rate_review),
                                label: const Text('去评价（待评价）',
                                    style: TextStyle(fontSize: 15))))),
                  // 左收藏（服务端 buttonInfo[0]），右主操作
                  if (collectBtn != null)
                    Row(children: [
                      _collectBtn(collectBtn),
                      Expanded(child: bottomBtn),
                    ])
                  else
                    bottomBtn,
                ]),
              ),
            ),
    );
  }

  Color _statusColor(String s) {
    if (s.contains('未开始')) return Colors.blue;
    if (s.contains('进行中')) return Colors.green;
    if (s.contains('已结束')) return Colors.grey;
    return Colors.orange;
  }

  Widget _quick(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: [
            Icon(icon, size: 22, color: kPrimary),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(fontSize: 12, color: Colors.black87)),
          ]),
        ),
      ),
    );
  }

  Widget _chipTag(String label, Color color) {
    return Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8)),
        child: Text(label,
            style: TextStyle(fontSize: 11, color: color)));
  }

  Widget _memberRow(Map<String, dynamic> m) {
    final uid = (m['uid'] ?? '').toString();
    final level = (m['level'] ?? '').toString();
    final sign = (m['signName'] ?? '未签到').toString();
    final realname = (m['realname'] ?? '').toString();
    final logo = (m['logo'] ?? '').toString();
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: uid.isNotEmpty
          ? () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => UserProfilePage(uid: uid, name: realname)))
          : null,
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            CircleAvatar(
                radius: 18,
                backgroundColor: Colors.blueGrey.shade100,
                child: logo.isNotEmpty
                    ? ClipOval(child: Image.network(logo,
                        width: 36, height: 36, fit: BoxFit.cover,
                        errorBuilder: (c, o, s) => const Icon(Icons.person,
                            size: 18, color: Colors.blueGrey)))
                    : const Icon(Icons.person, size: 18,
                        color: Colors.blueGrey)),
            const SizedBox(width: 10),
            Expanded(
                child: Row(children: [
                  Text(realname,
                      style: const TextStyle(fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  if (level.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _chipTag(level, _badgeColor(level))),
                ])),
            Text(sign,
                style: TextStyle(
                    fontSize: 11, color: _signColor(sign))),
          ])),
    );
  }
}

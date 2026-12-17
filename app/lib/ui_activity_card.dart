import 'package:flutter/material.dart';
import 'lib_appearance.dart';

/// 活动卡片 —— 收藏 / 我的活动 / 已评价 / 待办 共用。
/// 字段全部来自服务端 ActivityInfoEntity：
///   id, name, logo, address, startTime, endTime, joinStartTime, joinEndTime,
///   status, joinStatus, credit, star, content, pics
class ActivityCard extends StatelessWidget {
  const ActivityCard({
    super.key,
    required this.a,
    this.onTap,
    this.footer,
    this.trailing,
  });

  final Map<String, dynamic> a;
  final VoidCallback? onTap;
  final Widget? footer;
  final Widget? trailing;

  static String _t(dynamic v) => v == null ? '' : v.toString().trim();

  /// LUT 时间戳是 "yyyy-MM-dd HH:mm:ss"，列表里只显示 "MM-dd HH:mm"
  static String short(dynamic v) {
    final s = _t(v);
    if (s.length < 16) return s;
    return s.substring(5, 16);
  }

  static String span(dynamic a, dynamic b) {
    final x = short(a);
    final y = short(b);
    if (x.isEmpty && y.isEmpty) return '';
    return x.isEmpty ? y : (y.isEmpty ? x : '$x — $y');
  }

  @override
  Widget build(BuildContext context) {
    final logo = _t(a['logo']);
    final name = _t(a['name']);
    final addr = _t(a['address']);
    final span0 = span(a['startTime'], a['endTime']);
    final credit = _t(a['credit']);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: kSurface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.grey.shade200)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: logo.isEmpty
                      ? Container(
                          color: Colors.blueGrey.shade50,
                          child: const Icon(Icons.event,
                              size: 26, color: Colors.grey))
                      : Image.network(logo,
                          fit: BoxFit.cover,
                          errorBuilder: (c, o, s) => Container(
                              color: Colors.blueGrey.shade50,
                              child: const Icon(Icons.event,
                                  size: 26, color: Colors.grey))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name.isEmpty ? '活动' : name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      _line(Icons.schedule, span0),
                      _line(Icons.location_on, addr),
                      if (credit.isNotEmpty && credit != '0')
                        _line(Icons.stars_outlined, '学时 ' + credit),
                    ]),
              ),
              if (trailing != null) trailing!,
            ]),
            if (footer != null) ...[
              const Divider(height: 16),
              footer!,
            ],
          ]),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(children: [
        Icon(icon, size: 12, color: Colors.grey),
        const SizedBox(width: 4),
        Expanded(
            child: Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.black87))),
      ]),
    );
  }
}

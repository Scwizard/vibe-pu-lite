import 'package:shared_preferences/shared_preferences.dart';

import 'lib_api.dart';

/// 消息已读状态的本地持久化。
///
/// 服务端没有「标记已读」接口（官方 SysMsgAct 也只是列表 + 点击，
/// apis/msg/notice/read 只管 PU 广告公告），所以已读由客户端维护：
///   key = "<kind>:<稳定指纹>"，指纹取 id（校内）或 code+createdAt+title（系统）。
/// 按用户隔离（不同账号不串）。
class MsgRead {
  static String get _prefix => 'msg_read_' + (Api.s.uid.isEmpty ? 'anon' : Api.s.uid);

  static Future<Set<String>> load() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_prefix) ?? const []).toSet();
  }

  static Future<Set<String>> markAll(Iterable<String> keys) async {
    final p = await SharedPreferences.getInstance();
    final cur = (p.getStringList(_prefix) ?? const []).toSet();
    cur.addAll(keys);
    // 只保留最近 2000 条，避免无限增长
    final list = cur.toList();
    final trimmed = list.length > 2000
        ? list.sublist(list.length - 2000)
        : list;
    await p.setStringList(_prefix, trimmed);
    return cur;
  }

  static Future<Set<String>> mark(String key) => markAll([key]);

  static Future<void> clearAll() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_prefix);
  }
}

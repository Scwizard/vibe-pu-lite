import 'package:shared_preferences/shared_preferences.dart';

class Session {
  String lutToken = '';
  String goId = '0';
  String oauthToken = '';
  String oauthSecret = '';
  String uid = '';
  String userName = '';
  String schoolName = '';
  String schoolGoId = '';
  String schoolCode = '';
  String avatarUrl = '';
  String realname = '';
  // server-driven home quick entries (name/ico/type/url) -
  // in-memory only, refetched by Api.fetchAllEntry on the second-class tab
  List<Map<String, dynamic>> entries = [];
  int qrSeconds = 0;

  bool get loggedIn => uid.isNotEmpty;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    lutToken = p.getString('lut_token') ?? '';
    goId = p.getString('go_id') ?? '0';
    oauthToken = p.getString('oauth_token') ?? '';
    oauthSecret = p.getString('oauth_secret') ?? '';
    uid = p.getString('uid') ?? '';
    userName = p.getString('user_name') ?? '';
    schoolName = p.getString('school_name') ?? '';
    schoolGoId = p.getString('school_go_id') ?? '';
    qrSeconds = p.getInt('qr_seconds') ?? 0;
    schoolCode = p.getString('school_code') ?? '';
    avatarUrl = p.getString('avatar_url') ?? '';
    realname = p.getString('realname') ?? '';
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('lut_token', lutToken);
    await p.setString('go_id', goId);
    await p.setString('oauth_token', oauthToken);
    await p.setString('oauth_secret', oauthSecret);
    await p.setString('uid', uid);
    await p.setString('user_name', userName);
    await p.setString('school_name', schoolName);
    await p.setString('school_go_id', schoolGoId);
    await p.setInt('qr_seconds', qrSeconds);
    await p.setString('school_code', schoolCode);
    await p.setString('avatar_url', avatarUrl);
    await p.setString('realname', realname);
  }

  Future<void> clear() async {
    // IMPORTANT: reset in-memory state synchronously FIRST, so the UI
    // (loggedIn getter) flips immediately; persisting comes after.
    lutToken = '';
    goId = '0';
    oauthToken = '';
    oauthSecret = '';
    uid = '';
    userName = '';
    schoolName = '';
    schoolGoId = '';
    schoolCode = '';
    avatarUrl = '';
    realname = '';
    qrSeconds = 0;
    final p = await SharedPreferences.getInstance();
    await p.remove('lut_token');
    await p.remove('go_id');
    await p.remove('oauth_token');
    await p.remove('oauth_secret');
    await p.remove('uid');
    await p.remove('user_name');
    await p.remove('school_name');
    await p.remove('school_go_id');
    await p.remove('school_code');
    await p.remove('avatar_url');
    await p.remove('realname');
  }
}

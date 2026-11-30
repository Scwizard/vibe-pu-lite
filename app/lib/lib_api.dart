import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/cbc.dart';
import 'package:pointycastle/paddings/pkcs7.dart';
import 'package:pointycastle/api.dart';

import 'lib_session.dart';
import 'lib_web.dart';

class School {
  final String id;
  final String name;
  final String code;
  School(this.id, this.name, [this.code = '']);
}

/// Result of a login attempt.
class LoginResult {
  /// false when the account is bound to a phone and needs SMS check
  final bool done;
  final String checkPhone;
  final String checkUsername;
  final String checkSid;
  LoginResult({this.done = true, this.checkPhone = '', this.checkUsername = '', this.checkSid = ''});
}

class Api {
  static const legacyBase = 'https://pocketuni.net';
  static const lutBase = 'https://apis.pocketuni.net/';
  static const ua = 'client:Android version:7.1.39 Product:Pixel 6 OsVersion:12';
  static const device = 'app';

  static final Session s = Session();

  /// A login only counts once the session is bound to a school. Old builds
  /// could log in without a school (sid:0) => empty goId => native calls
  /// still work (LUT is lenient) but the web/uc APIs 401 "Please Login".
  static bool get sessionOk =>
      s.loggedIn && s.schoolGoId.isNotEmpty && s.goId.isNotEmpty && s.goId != '0';

  static Map<String, String> get legacyHeaders => {
        'User-Agent': ua,
        if (s.oauthToken.isNotEmpty) 'oauth_token': s.oauthToken,
        if (s.oauthSecret.isNotEmpty)
          'oauth_token_secret': s.oauthSecret,
      };

  // ---- request wrappers (25s timeout so nothing can spin forever) ----

  static Future<http.Response> _get(Uri uri, {Map<String, String>? headers}) =>
      http.get(uri, headers: headers).timeout(const Duration(seconds: 25));

  static Future<http.Response> _post(Uri uri,
          {Map<String, String>? headers, Object? body, Encoding? encoding}) =>
      http.post(uri, headers: headers, body: body, encoding: encoding)
          .timeout(const Duration(seconds: 25));

  // ---- X-Sign (official HeadInterceptor, libsecure_lib_v2 / libcstring_encrypt) ----
  // AES-128-CBC, key fixed in the official .so, IV = 16 random bytes,
  // output = base64(IV || PKCS7 ciphertext), payload = {echo, client, timestamp}
  static final Uint8List _xsignKey = Uint8List.fromList(
      [0x79, 0x79, 0x00, 0x13, 0x05, 0x31, 0x02, 0x2b, 0x0d, 0x11, 0x0b, 0x09, 0x04, 0x1d, 0x3c, 0x0b]);
  static final Random _rng = Random.secure();

  static String xsign() {
    final obj = {
      'echo': _uuid(),
      'client': 'android',
      'timestamp': (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString(),
    };
    final plain = Uint8List.fromList(utf8.encode(jsonEncode(obj)));
    final pad = 16 - plain.length % 16;
    final padded = Uint8List(plain.length + pad)
      ..setRange(0, plain.length, plain);
    for (var i = plain.length; i < padded.length; i++) {
      padded[i] = pad;
    }
    final iv = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      iv[i] = _rng.nextInt(256);
    }
    // AES-128-CBC with manual chaining (version independent)
    final engine = AESEngine()..init(true, KeyParameter(_xsignKey));
    final out = Uint8List(padded.length);
    final block = Uint8List(16);
    var prev = iv;
    for (var i = 0; i < padded.length; i += 16) {
      for (var j = 0; j < 16; j++) {
        block[j] = padded[i + j] ^ prev[j];
      }
      engine.processBlock(block, 0, out, i);
      prev = Uint8List.sublistView(out, i, i + 16);
    }
    final res = Uint8List(16 + out.length)
      ..setRange(0, 16, iv)
      ..setRange(16, 16 + out.length, out);
    return base64Encode(res);
  }

  static String _uuid() {
    // 8-4-4-4-12 hex, version/variant bits set like java UUID
    final b = List<int>.generate(16, (_) => _rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int x) => x.toRadixString(16).padLeft(2, '0');
    return '${h(b[0])}${h(b[1])}${h(b[2])}${h(b[3])}-${h(b[4])}${h(b[5])}-${h(b[6])}${h(b[7])}-${h(b[8])}${h(b[9])}-${h(b[10])}${h(b[11])}${h(b[12])}${h(b[13])}${h(b[14])}${h(b[15])}';
  }

  /// LUT headers incl. Authorization + X-Sign (official app adds X-Sign to every LUT call)
  static Map<String, String> lutHeaders() => {
        'User-Agent': ua,
        'Content-Type': 'application/json',
        'X-Sign': xsign(),
        if (s.lutToken.isNotEmpty)
          'Authorization': 'Bearer ' + s.lutToken + ':' + s.goId,
      };

  static Future<Map<String, dynamic>> legacyGet(String mod, String act,
      [Map<String, String> extra = const {}]) async {
    final params = <String, String>{
      'app': 'api',
      'mod': mod,
      'act': act,
      if (s.oauthToken.isNotEmpty) 'oauth_token': s.oauthToken,
      if (s.oauthSecret.isNotEmpty)
        'oauth_token_secret': s.oauthSecret,
      ...extra,
    };
    final uri = Uri.parse('$legacyBase/index.php')
        .replace(queryParameters: params);
    final r = await _get(uri, headers: legacyHeaders);
    return _json(r);
  }

  static Future<Map<String, dynamic>> legacyPost(String mod, String act,
      [Map<String, String> extra = const {}]) async {
    final q = Uri.parse('$legacyBase/index.php')
        .replace(queryParameters: {'app': 'api', 'mod': mod, 'act': act});
    final body = <String, String>{
      if (s.oauthToken.isNotEmpty) 'oauth_token': s.oauthToken,
      if (s.oauthSecret.isNotEmpty)
        'oauth_token_secret': s.oauthSecret,
      ...extra,
    };
    final r = await _post(q,
        headers: {
          ...legacyHeaders,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: body);
    return _json(r);
  }

  /// LUT new-style API (official web protocol, device = pu_app)
  static Future<Map<String, dynamic>> lutPost(String path,
      Map<String, dynamic> json) async {
    final r =
        await _post(Uri.parse(lutBase + path), headers: lutHeaders(), body: jsonEncode(json));
    return _json(r);
  }

  /// 签到员: events the current account may check people in for.
  /// Empty list = no 发起人/管理员/签到员 role on any event (server-enforced).
  static Future<List<Map<String, dynamic>>> canSignList() async {
    try {
      final r =
          await _get(Uri.parse(lutBase + 'apis/activity/canSignList'), headers: lutHeaders());
      final m = await _json(r);
      final d = (m['data'] as Map?) ?? const {};
      final l = (d['list'] as List?) ?? const [];
      return l.where((e) => e is Map)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// 签到员 scans a student QR -> check in / out (official
  /// apis/activity/signIn | signOut). mid = the student's uid from the QR.
  static Future<Map<String, dynamic>> scanSign(
      int activityId, String mid, bool signOut) async {
    return lutPost('apis/activity/' + (signOut ? 'signOut' : 'signIn'),
        {'activityId': activityId, 'mid': mid});
  }

  /// Official home quick-entry list - the exact call the official app makes
  /// (HomeLutFrag -> CommentApi.getAllEntry -> NetworkApi.getToken, which is
  /// the legacy oauth pair from the login response). type "2" = web page and
  /// the server serves a mobile.pocketuni.net URL (the mobile build); type
  /// "1" = native page in the official app (we keep a web fallback for it).
  static Future<void> fetchAllEntry() async {
    final ot = s.oauthToken;
    final os = s.oauthSecret;
    if (ot.isEmpty) return;
    try {
      final uri = Uri.parse(legacyBase + '/api/article/allEntry').replace(
          queryParameters: {'oauth_token': ot, 'oauth_token_secret': os});
      final r = await _post(uri,
          headers: {'User-Agent': ua, 'Content-Type': 'application/json'},
          body: '');
      final m = await _json(r);
      final c = m['content'];
      if (c is List && c.isNotEmpty) {
        s.entries = c.where((e) => e is Map)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (_) {}
  }

  /// 青年资讯 feed (official HeadLinesActivity / H5 /news/list ->
  /// POST pocketuni.net/api/article/spiderArticleList, legacy oauth pair).
  static Future<List<Map<String, dynamic>>> youthNews(
      {int page = 1, int count = 10, int tagId = 0}) async {
    final ot = s.oauthToken;
    final os = s.oauthSecret;
    if (ot.isEmpty) return const [];
    final uri = Uri.parse(legacyBase + '/api/article/spiderArticleList').replace(
        queryParameters: {'oauth_token': ot, 'oauth_token_secret': os});
    final body = <String, dynamic>{'page': page, 'count': count};
    if (tagId > 0) body['tag_id'] = tagId;
    final r = await _post(uri,
        headers: {'User-Agent': ua, 'Content-Type': 'application/json'},
        body: jsonEncode(body));
    final m = await _json(r);
    if (m['code'].toString() != '0') return const [];
    final c = m['content'];
    if (c is! List) return const [];
    return c.where((e) => e is Map)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// 学分认定 category tree (official applyNew /search -> GET apis/apply/list)
  static Future<List<Map<String, dynamic>>> applyCategoryList() async {
    final r = await _get(Uri.parse(lutBase + 'apis/apply/list'), headers: lutHeaders());
    final m = await _json(r);
    if (m['code'].toString() != '0') return const [];
    final c = (m['data'] as Map?)?['list'];
    if (c is! List) return const [];
    return c.where((e) => e is Map)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// 问卷调查 list (official applyNew /questionnaire -> POST apis/survey/list)
  static Future<Map<String, dynamic>> surveyList(
      {int page = 1, int limit = 10}) async {
    final m = await lutPost('apis/survey/list', {'page': page, 'limit': limit});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    if (d is! Map) return const {};
    final rawList = (d['list'] as List?) ?? const [];
    final copy = <Map<String, dynamic>>[];
    for (final e in rawList) {
      if (e is Map) copy.add(Map<String, dynamic>.from(e));
    }
    return {
      'list': copy,
      'pageInfo': d['pageInfo'] is Map
          ? Map<String, dynamic>.from(d['pageInfo'])
          : const <String, dynamic>{},
    };
  }

  /// 活动案例 list (official /activity/#/event -> legacy Event/bestEventList)
  static Future<List<Map<String, dynamic>>> bestEventList() async {
    if (s.oauthToken.isEmpty) return const [];
    try {
      final m = await legacyPost('Event', 'bestEventList');
      final c = m['content'];
      if (c is Map) {
        final l = c['list'];
        if (l is List) {
          return l.where((e) => e is Map)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      }
      if (c is List) {
        return c.where((e) => e is Map)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// 活动案例 banner (official /activity top carousel -> /api/article/best)
  static Future<List<Map<String, dynamic>>> bestArticleBanners() async {
    if (s.oauthToken.isEmpty) return const [];
    try {
      final uri = Uri.parse(legacyBase + '/api/article/best').replace(
          queryParameters: {
            'oauth_token': s.oauthToken,
            'oauth_token_secret': s.oauthSecret
          });
      final r = await _post(uri,
          headers: {'User-Agent': ua, 'Content-Type': 'application/json'}, body: '');
      final m = await _json(r);
      if (m['code'].toString() != '0') return const [];
      final c = m['content'];
      if (c is Map) {
        final l = c['list'];
        if (l is List) {
          return l.where((e) => e is Map)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  static Future<Map<String, dynamic>> _json(http.Response r) async {
    final t = utf8.decode(r.bodyBytes, allowMalformed: true);
    if (t.isEmpty) {
      // empty body on a 4xx/5xx with a live token = session problem
      if (r.statusCode == 401 && (s.lutToken.isNotEmpty || s.oauthToken.isNotEmpty)) {
        _fireAuthLost('登录已过期，请重新登录');
      }
      return {'code': 'http_' + r.statusCode.toString(), 'body': ''};
    }
    try {
      final m2 = jsonDecode(t) as Map<String, dynamic>;
      final codeStr = (m2['code'] ?? '').toString();
      final msgStr = '${m2['msg'] ?? m2['message'] ?? ''}';
      // LUT: {"code":401,"msg":"Please Login"}
      // legacy: {"code":"00001","message":"认证失败"}
      final authLost = codeStr == '401' ||
          (codeStr == '00001' && msgStr.contains('认证')) ||
          msgStr.contains('Please Login') ||
          r.statusCode == 401;
      if (authLost && (s.lutToken.isNotEmpty || s.oauthToken.isNotEmpty)) {
        _fireAuthLost('登录已过期，请重新登录');
      }
      return m2;
    } catch (_) {
      return {
        'code': 'bad_json',
        'raw': t.length > 300 ? t.substring(0, 300) : t
      };
    }
  }

  // ---- school ----

  /// School list: official uc/school/list (id=go_id) + legacy code mapping
  static Future<List<School>> schoolList() async {
    final r = await _get(Uri.parse(lutBase + 'uc/school/list'),
        headers: {'User-Agent': ua});
    final m = await _json(r);
    final d = (m['data'] as Map?) ?? const {};
    final list = (d['list'] as List?) ?? const [];
    // legacy list carries the numeric school code (needed for global activity list)
    final Map<String, String> codeByName = {};
    try {
      final uri = Uri.parse('$legacyBase/index.php')
          .replace(queryParameters: {'app': 'api', 'mod': 'Sitelist', 'act': 'getSchools'});
      final r2 = await _get(uri, headers: legacyHeaders);
      final t2 = utf8.decode(r2.bodyBytes, allowMalformed: true);
      final decoded = jsonDecode(t2);
      final ll = decoded is List ? decoded : const [];
      for (final e in ll) {
        if (e is Map) {
          codeByName[((e['name'] ?? '').toString())] =
              ((e['school'] ?? '').toString());
        }
      }
    } catch (_) {}
    return list
        .map((e) {
          final name = ((e as Map)['name'] ?? '').toString();
          return School(((e)['id'] ?? '').toString(), name,
              codeByName[name] ?? '');
        })
        .toList();
  }

  static Future<void> pickSchool(School sc) async {
    s.schoolName = sc.name;
    s.schoolGoId = sc.id;
    s.schoolCode = sc.code;
    await s.save();
  }

  // ---- login (web protocol, device=pu_app) ----

  static bool _isPhone(String t) => t.length == 11 && t.startsWith('1');

  /// Main login: account (学号 or 手机号) + password.
  static Future<LoginResult> loginAccount(String account, String password) async {
    final sid = int.tryParse(s.schoolGoId) ?? 0;
    Map<String, dynamic> body;
    if (_isPhone(account)) {
      // phone+password: resolve username first (uc/active/phone)
      String uname = '';
      try {
        final pm = await lutPost('uc/active/phone', {'phone': account, 'sid': sid});
        uname = _digUsername(pm);
      } catch (_) {}
      body = {
        'sid': sid,
        'device': device,
        'phone': account,
        'userName': uname,
        'password': password,
      };
    } else {
      body = {
        'userName': account,
        'password': password,
        'sid': sid,
        'device': device,
      };
    }
    final m = await lutPost('uc/user/login', body);
    final lr = _interpret(m);
    if (lr.done && (s.oauthToken.isEmpty || s.oauthSecret.isEmpty)) {
      // The LUT response did not carry the legacy oauth pair (it only does so
      // for accounts the server links to the old system). Fall back to the
      // official legacy login itself (X-Sign via the bundled secure lib) to
      // obtain the pair the banner/event APIs require.
      try {
        final ll = await PuWeb.legacyLogin(account, password);
        if (ll != null) {
          s.oauthToken = ll['token'] ?? '';
          s.oauthSecret = ll['secret'] ?? '';
          s.save();
        }
      } catch (_) {}
    }
    return lr;
  }

  /// SMS verification login (type 8, web protocol)
  static Future<bool> loginPhoneCode(String phone, String code,
      {String username = '', String sid = ''}) async {
    final m = await lutPost('uc/user/login', {
      'device': device,
      'type': 8,
      'sid': int.tryParse(sid == '' ? s.schoolGoId : sid) ?? 0,
      'userName': username,
      'phone': phone,
      'code': code,
    });
    final lr = _interpret(m);
    if (!lr.done) {
      throw Exception('需要再次短信验证');
    }
    return lr.done;
  }

  /// Send SMS verification code (web: uc/active/verification/code)
  static Future<void> sendVerifyCode(String phone) async {
    final m = await lutPost('uc/active/verification/code',
        {'phone': phone, 'codeType': 0});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
  }

  static String _digUsername(Map<String, dynamic> m) {
    dynamic d = m['data'];
    if (d is Map) {
      for (final k in ['username', 'userName', 'user_name']) {
        final v = d[k];
        if (v != null && v.toString().isNotEmpty) return v.toString();
      }
    }
    if (d is List && d.isNotEmpty) {
      final e0 = d[0];
      if (e0 is Map) {
        for (final k in ['username', 'userName', 'user_name']) {
          final v = e0[k];
          if (v != null && v.toString().isNotEmpty) return v.toString();
        }
      }
    }
    return '';
  }

  /// Parse web login response: ok / mobileLogin.needCheck / error
  static LoginResult _interpret(Map<String, dynamic> m) {
    final code = m['code'] == null ? '' : m['code'].toString();
    if (code != '0') {
      throw Exception(code + ' ' + (m['message'] ?? '').toString());
    }
    final d = (m['data'] as Map?) ?? const {};
    final mob = (d['mobileLogin'] as Map?) ?? const {};
    if (mob.isNotEmpty && (mob['needCheck'] == true || (mob['needCheck'] ?? '').toString() == '1')) {
      return LoginResult(
          done: false,
          checkPhone: (mob['phone'] ?? '').toString(),
          checkUsername: (mob['username'] ?? '').toString(),
          checkSid: (mob['sid'] ?? '').toString());
    }
    s.lutToken = (d['token'] ?? '').toString();
    // d['sid'] may be null OR an empty string on some responses — fall back
    // to the selected school's go id in both cases, or the web gets sid ''
    // and every uc API answers 401 "Please Login".
    final sidStr = (d['sid'] == null ? '' : d['sid'].toString()).trim();
    s.goId = sidStr.isNotEmpty ? sidStr : s.schoolGoId;
    final old = (d['oldUserInfo'] as Map?) ?? const {};
    s.oauthToken = (old['oauth_token'] ?? '').toString();
    s.oauthSecret = (old['oauth_token_secret'] ?? '').toString();
    // Official QR uses baseUserInfo.id (14-digit) + username (LoginAct:512)
    final bui = (d['baseUserInfo'] as Map?) ?? const {};
    s.avatarUrl = ((bui['avatar'] as Map?)?['url'] ?? '').toString();
    s.realname = (bui['realname'] ?? '').toString();
    s.uid = (bui['id'] ?? '').toString();
    s.userName = (bui['username'] ?? '').toString();
    s.qrSeconds = int.tryParse((bui['qrCodeSeconds'] ?? '').toString()) ?? 0;
    if (s.uid.isEmpty || s.userName.isEmpty) {
      final ui = (old['user_info'] as Map?) ?? const {};
      if (s.uid.isEmpty) s.uid = (ui['uid'] ?? '').toString();
      if (s.userName.isEmpty) {
        s.userName = (ui['user_name'] ?? ui['username'] ?? '').toString();
      }
    }
    if (s.uid.isEmpty) {
      throw Exception('登录成功但响应里没有 uid: ' + d.toString().substring(0, d.toString().length > 200 ? 200 : d.toString().length));
    }
    s.save();
    return LoginResult(done: true);
  }

  /// Official LUT server time (MyQRCodeAct -> apis/system/time), with retries
  static Future<int> sysTime() async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final r = await _get(Uri.parse(lutBase + 'apis/system/time'),
            headers: lutHeaders());
        final m = await _json(r);
        final d = (m['data'] as Map?) ?? const {};
        dynamic v = d['timestamp'];
        if (v == null) v = m['timestamp'];
        final n = v == null ? null : int.tryParse(v.toString());
        if (n != null) return n;
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 800));
    }
    // last resort: legacy getTimestamp
    return serverTimestamp();
  }

  /// server timestamp (official getTimestamp)
  static Future<int> serverTimestamp() async {
    final m = await legacyGet('sitelist', 'getTimestamp');
    dynamic v = m['timestamp'];
    if (v == null && m['data'] is Map) v = (m['data'] as Map)['timestamp'];
    if (v == null) throw Exception('no timestamp: ' + m.toString());
    final n = int.tryParse(v.toString());
    if (n == null) throw Exception('bad timestamp: ' + v.toString());
    return n;
  }

  /// second-classroom event list (official Event/schoolEventList)
  static Future<Map<String, dynamic>> schoolEventList() =>
      legacyPost('Event', 'schoolEventList');

  // ---------------- 第二课堂 activity feed ----------------

  /// All school second-class activities (official HomeActivityFrag path).
  /// [filters] maps filter node key -> selected id(s), e.g. {'categorys':[1,2],'status':2,'sort':1}
  static Future<Map<String, dynamic>> activityList(
      {int page = 1,
      int limit = 10,
      String title = '',
      Map<String, dynamic> filters = const {}}) async {
    final body = <String, dynamic>{'page': page, 'limit': limit};
    if (title.isNotEmpty) body['title'] = title;
    body.addAll(filters);
    final m = await lutPost('apis/activity/list', body);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    if (d is! Map) return const {};
    final rawList = (d['list'] as List?) ?? const [];
    final copy = <Map<String, dynamic>>[];
    for (final e in rawList) {
      if (e is Map) copy.add(Map<String, dynamic>.from(e));
    }
    return {
      'list': copy,
      'pageInfo': d['pageInfo'] is Map
          ? Map<String, dynamic>.from(d['pageInfo'])
          : const <String, dynamic>{},
    };
  }

  /// Global/top activities strip (official HomeContentFragment path).
  static Future<List<Map<String, dynamic>>> globalActivityList(
      {int page = 1, int limit = 10}) async {
    if (s.schoolCode.isEmpty) return const [];
    final body = {
      'sid': int.tryParse(s.schoolCode) ?? 0,
      'page': page,
      'limit': limit,
    };
    final m = await lutPost('apis/global/activity/list', body);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') return const [];
    final d = (m['data'] as Map?) ?? const {};
    final list = (d['list'] as List?) ?? const [];
    return list.where((e) => e is Map).map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  /// 二课部落 list (official FindTribeFrag -> apis/tribe/list)
  static Future<Map<String, dynamic>> tribeList(
      {int page = 1, int limit = 20, String title = ''}) async {
    final body = <String, dynamic>{'page': page, 'limit': limit};
    if (title.isNotEmpty) body['title'] = title;
    final m = await lutPost('apis/tribe/list', body);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    if (d is! Map) return const {};
    final rawList = (d['list'] as List?) ?? const [];
    final copy = <Map<String, dynamic>>[];
    for (final e in rawList) {
      if (e is Map) copy.add(Map<String, dynamic>.from(e));
    }
    return {
      'list': copy,
      'pageInfo': d['pageInfo'] is Map
          ? Map<String, dynamic>.from(d['pageInfo'])
          : const <String, dynamic>{},
    };
  }

  /// My activity list by status (official MyActivityAct ->
  /// POST apis/activity/myList/new). type: 1=未开始 2=进行中 3=已结束
  /// 4=已完结 5=报名待审核.
  static Future<Map<String, dynamic>> myActivityList(
      {int type = 5, int page = 1, int limit = 20}) async {
    final m = await lutPost('apis/activity/myList/new', {
      'type': type,
      'page': page,
      'limit': limit,
    });
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    if (d is! Map) return const {};
    final rawList = (d['list'] as List?) ?? const [];
    final copy = <Map<String, dynamic>>[];
    for (final e in rawList) {
      if (e is Map) copy.add(Map<String, dynamic>.from(e));
    }
    return {
      'list': copy,
      'pageInfo': d['pageInfo'] is Map
          ? Map<String, dynamic>.from(d['pageInfo'])
          : const <String, dynamic>{},
    };
  }

  // ---------------- 活动评价 (official AddEvaluateAct) ----------------

  /// 待评价 activities (official home todo -> POST apis/todo/evaluate).
  static Future<Map<String, dynamic>> evaluateTodo(
      {int page = 1, int limit = 20}) async {
    final m = await lutPost('apis/todo/evaluate', {'page': page, 'limit': limit});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    if (d is! Map) return const {};
    final rawList = (d['list'] as List?) ?? const [];
    final copy = <Map<String, dynamic>>[];
    for (final e in rawList) {
      if (e is Map) copy.add(Map<String, dynamic>.from(e));
    }
    return {
      'list': copy,
      'pageInfo': d['pageInfo'] is Map
          ? Map<String, dynamic>.from(d['pageInfo'])
          : const <String, dynamic>{},
    };
  }

  /// Submit an activity review (official apis/activity/evaluate/add).
  /// [pics] = attached file ids from uploadImages().
  static Future<String> evaluateAdd(int activityId,
      {int star = 5,
      String content = '',
      List<int> pics = const []}) async {
    final body = <String, dynamic>{
      'activityId': activityId,
      'star': star,
      'content': content,
    };
    if (pics.isNotEmpty) body['pics'] = pics;
    final m = await lutPost('apis/activity/evaluate/add', body);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    return 'ok';
  }

  /// OSS (Qiniu) upload token (official GET uc/oss/token).
  static Future<Map<String, dynamic>> ossToken() async {
    final r = await _get(Uri.parse(lutBase + 'uc/oss/token'), headers: lutHeaders());
    final m = await _json(r);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    return d is Map ? d.cast<String, dynamic>() : const {};
  }

  /// Upload images the official way (UploadFileHelper):
  /// uc/oss/token -> Qiniu direct put -> uc/attach/upload -> file ids.
  static Future<List<int>> uploadImages(
      List<Uint8List> bytes, List<String> names) async {
    final t = await ossToken();
    final qToken = (t['token'] ?? '').toString();
    final bucket = (t['bucket'] ?? '').toString();
    final object = (t['object'] ?? '').toString();
    if (qToken.isEmpty) throw Exception('oss token empty');
    final files = <Map<String, dynamic>>[];
    for (var i = 0; i < bytes.length; i++) {
      final name = names[i];
      final key = object + name;
      var uploaded = false;
      // Qiniu upload hosts by region; the SDK auto-detects, we probe in order.
      for (final host in const [
        'https://upload.qiniup.com',
        'https://upload-z2.qiniup.com',
        'https://upload-z1.qiniup.com'
      ]) {
        try {
          final req = http.MultipartRequest('POST', Uri.parse(host))
            ..fields['token'] = qToken
            ..fields['key'] = key
            ..files.add(http.MultipartFile.fromBytes('file', bytes[i], filename: name));
          final streamed = await req.send().timeout(const Duration(seconds: 90));
          final res = await http.Response.fromStream(streamed);
          if (res.statusCode == 200) {
            final j = jsonDecode(res.body) as Map<String, dynamic>;
            if (j['key'] != null) {
              files.add({'attchType': bucket, 'name': name, 'path': j['key']});
              uploaded = true;
              break;
            }
          }
        } catch (_) {}
      }
      if (!uploaded) throw Exception('图片上传失败：$name');
    }
    final m = await lutPost('uc/attach/upload', {'list': files});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = (m['data'] is Map) ? (m['data'] as Map) : const {};
    final ids = d['ids'];
    if (ids is! List || ids.isEmpty) throw Exception('attach upload no ids');
    return ids.map((e) => int.tryParse(e.toString()) ?? 0).toList();
  }

  /// 二课部落 detail (official TribeDetailAct -> POST apis/tribe/info, field tribeID int)
  static Future<Map<String, dynamic>> tribeInfo(int id) async {
    final m = await lutPost('apis/tribe/info', {'tribeID': id});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    return d is Map ? d.cast<String, dynamic>() : const {};
  }

  /// My join/apply record for a tribe (official getMyJoinInfo).
  /// Returns null when not a member/applicant (server code 106005).
  static Future<Map<String, dynamic>?> tribeJoinInfo(int id) async {
    final m = await lutPost('apis/tribe/joinInfo', {'tribeId': id});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') return null;
    final d = m['data'];
    return d is Map ? d.cast<String, dynamic>() : const {};
  }

  /// Apply to join a tribe (official JoinInLutTribeAct -> POST apis/tribe/join).
  /// Server auto-fills profile fields (realname/college/major/class...).
  static Future<String> tribeJoin(
      int id, {String reason = '', String hobby = ''}) async {
    final m = await lutPost('apis/tribe/join', {
      'tribeID': id,
      'reason': reason,
      'hobby': hobby,
      'joinMsg': '',
      'allowAdjust': 1,
    });
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    return 'ok';
  }

  /// Cancel a pending join application (official /apis/tribe/cancel, tribeId int).
  static Future<String> tribeCancel(int id) async {
    final m = await lutPost('apis/tribe/cancel', {'tribeId': id});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    return 'ok';
  }

  /// 部落成员（带搜索）— 官方 TribeMemberAct / apis/tribe/memberList
  /// {tribeId,page,limit:20,key}
  static Future<Map<String, dynamic>> tribeMembers(
      int id, {int page = 1, String key = ''}) async {
    final m = await lutPost('apis/tribe/memberList', {
      'tribeId': id,
      'page': page,
      'limit': 20,
      'key': key,
    });
    return _listPage(m);
  }

  /// 待审核成员 — 官方 TribeAuditMemberAct / apis/tribe/member/auditList
  static Future<Map<String, dynamic>> tribeAuditList(
      int id, {int page = 1, String key = ''}) async {
    final m = await lutPost('apis/tribe/member/auditList', {
      'tribeId': id,
      'page': page,
      'limit': 20,
      'key': key,
    });
    return _listPage(m);
  }

  /// 通过加入申请 — apis/tribe/member/pass {tribeId,uids:[..]}
  static Future<void> tribePass(int id, List<String> uids) async {
    _ok(await lutPost('apis/tribe/member/pass', {
      'tribeId': id,
      'uids': uids.map(int.tryParse).whereType<int>().toList(),
    }));
  }

  /// 拒绝加入申请 — apis/tribe/member/reject {tribeId,uids:[..],reason}
  static Future<void> tribeReject(int id, List<String> uids,
      {String reason = ''}) async {
    _ok(await lutPost('apis/tribe/member/reject', {
      'tribeId': id,
      'uids': uids.map(int.tryParse).whereType<int>().toList(),
      'reason': reason,
    }));
  }

  /// 移除成员 — apis/tribe/member/del {tribeId,uids:[..],reason}
  static Future<void> tribeRemoveMember(int id, List<String> uids,
      {String reason = ''}) async {
    _ok(await lutPost('apis/tribe/member/del', {
      'tribeId': id,
      'uids': uids.map(int.tryParse).whereType<int>().toList(),
      'reason': reason,
    }));
  }

  /// 部门列表 — apis/tribe/depart/list {tribeId}（无分页）
  static Future<List<Map<String, dynamic>>> tribeDeparts(int id) async {
    final m = await lutPost('apis/tribe/depart/list', {'tribeId': id});
    _ok(m);
    final d = m['data'];
    final raw = d is List ? d : (d is Map ? (d['list'] ?? const []) : const []);
    final out = <Map<String, dynamic>>[];
    for (final e in (raw as List? ?? const [])) {
      if (e is Map) out.add(Map<String, dynamic>.from(e));
    }
    return out;
  }

  /// 部门成员 — apis/tribe/depart/memberList {page,limit,tribeId,departID}
  static Future<Map<String, dynamic>> tribeDepartMembers(int id, String departId,
      {int page = 1}) async {
    final m = await lutPost('apis/tribe/depart/memberList', {
      'page': page,
      'limit': 20,
      'tribeId': id,
      'departID': int.tryParse(departId) ?? 0,
    });
    return _listPage(m);
  }

  /// 相册上传 — apis/tribe/gallery/add {tribeId,pic:[fileId..]}
  static Future<void> tribeGalleryAdd(int id, List<String> fileIds) async {
    _ok(await lutPost('apis/tribe/gallery/add', {
      'tribeId': id,
      'pic': fileIds.map(int.tryParse).whereType<int>().toList(),
    }));
  }

  /// 删除相册图 — apis/tribe/gallery/del {id}
  static Future<void> tribeGalleryDel(String galleryId) async {
    _ok(await lutPost('apis/tribe/gallery/del', {
      'id': int.tryParse(galleryId) ?? 0,
    }));
  }

  /// 发布部落公告 — apis/tribe/news/add {tribeId,title,content,pic:[..]}
  static Future<void> tribeNewsAdd(int id, String title, String content,
      {List<String> fileIds = const []}) async {
    _ok(await lutPost('apis/tribe/news/add', {
      'tribeId': id,
      'title': title,
      'content': content,
      'pic': fileIds.map(int.tryParse).whereType<int>().toList(),
    }));
  }

  /// 收藏/取消收藏部落 — apis/tribe/collect/add|del {tribeId}
  static Future<void> tribeCollectAdd(int id) async {
    _ok(await lutPost('apis/tribe/collect/add', {'tribeId': id}));
  }

  static Future<void> tribeCollectDel(int id) async {
    _ok(await lutPost('apis/tribe/collect/del', {'tribeId': id}));
  }

  /// 我的部落 — apis/tribe/myList {type,page,limit}
  /// 实测：type 必须是 JSON number，传字符串会 500 type mismatch。
  /// type: 1 已加入 / 2 我管理 / 3 我创建
  static Future<Map<String, dynamic>> tribeMyList(
      {int type = 1, int page = 1}) async {
    return _listPage(await lutPost('apis/tribe/myList', {
      'type': type,
      'page': page,
      'limit': 20,
    }));
  }

  /// 部落待办 — apis/todo/TribeTodo {page,limit}
  static Future<Map<String, dynamic>> tribeTodo({int page = 1}) async {
    return _listPage(await lutPost('apis/todo/TribeTodo', {
      'page': page,
      'limit': 20,
    }));
  }

  /// Leave a tribe (official GET apis/tribe/exit/{id}).
  static Future<String> tribeExit(int id) async {
    final r = await _get(Uri.parse(lutBase + 'apis/tribe/exit/$id'),
        headers: lutHeaders());
    final m = await _json(r);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    return 'ok';
  }

  /// 二课部落 news / gallery / members (official TribeDetailAct sections,
  /// all take tribeId as a JSON number).
  static Future<Map<String, dynamic>> tribeSection(
      String name, int id, {int page = 1, int limit = 10}) async {
    final m = await lutPost('apis/tribe/' + name, {
      'tribeId': id,
      'page': page,
      'limit': limit,
    });
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    if (d is! Map) return const {};
    final rawList = (d['list'] as List?) ?? const [];
    final copy = <Map<String, dynamic>>[];
    for (final e in rawList) {
      if (e is Map) copy.add(Map<String, dynamic>.from(e));
    }
    return {
      'list': copy,
      'pageInfo': d['pageInfo'] is Map
          ? Map<String, dynamic>.from(d['pageInfo'])
          : const <String, dynamic>{},
    };
  }

  /// 活动案例 nationwide ranking (official /activity/#/event NewListRank
  /// -> POST apis/activity/grade; order 0=热门, 1=最新).
  static Future<Map<String, dynamic>> caseGradeList(
      {int page = 1, int limit = 10, int order = 0}) async {
    final m = await lutPost('apis/activity/grade', {
      'page': page,
      'limit': limit,
      'order': order,
    });
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final d = m['data'];
    if (d is! Map) return const {};
    final rawList = (d['list'] as List?) ?? const [];
    final copy = <Map<String, dynamic>>[];
    for (final e in rawList) {
      if (e is Map) copy.add(Map<String, dynamic>.from(e));
    }
    return {
      'list': copy,
      'pageInfo': d['pageInfo'] is Map
          ? Map<String, dynamic>.from(d['pageInfo'])
          : const <String, dynamic>{},
    };
  }

  /// Filter tree (official FilterDialog -> mapping/data eventFilter)
  static Future<List<Map<String, dynamic>>> eventFilterTree() async {
    final m = await lutPost('apis/mapping/data', {'key': 'eventFilter'});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') return const [];
    final d = (m['data'] as Map?) ?? const {};
    final list = (d['list'] as List?) ?? const [];
    return list.where((e) => e is Map).map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  /// Todo counts for 待签到/待签退/待评价
  static Future<int> todoCount(String name) async {
    try {
      final m = await lutPost('apis/todo/' + name, {'page': 1, 'limit': 1});
      final d = (m['data'] as Map?) ?? const {};
      final pg = (d['pageInfo'] as Map?) ?? const {};
      final n = pg['count'];
      if (n != null) return int.tryParse(n.toString()) ?? 0;
      final list = (d['list'] as List?) ?? const [];
      return list.length;
    } catch (_) {
      return 0;
    }
  }

  /// My-page stats: credit(实践学时) cx(诚信度) puAmount(PU银豆) etc.
  static Future<Map<String, dynamic>> pcInfo() async {
    final m = await lutPost('apis/user/pc-info', {});
    final d = m['data'];
    return d is Map ? d.cast<String, dynamic>() : const {};
  }

  /// safe string value from a data map
  static String pcValue(Map<String, dynamic> m, String k) {
    final v = m[k];
    return v == null ? '' : v.toString();
  }

  /// 站内信
  static Future<Map<String, dynamic>> msgAll() async {
    final r = await _get(Uri.parse(lutBase + 'apis/msg/all'),
        headers: lutHeaders());
    return _json(r);
  }

  /// Like infocurr but never fires the global auth-lost handler; returns
  /// null on any failure. Used to best-effort seed the in-app web.
  static Future<Map<String, dynamic>?> infocurrQuiet() async {
    try {
      final r = await _get(Uri.parse(lutBase + 'uc/user/infocurr'),
          headers: lutHeaders());
      final t = utf8.decode(r.bodyBytes, allowMalformed: true);
      if (t.isEmpty) return null;
      final m2 = jsonDecode(t) as Map<String, dynamic>;
      if (m2['code'].toString() != '0') return null;
      final d = m2['data'];
      return d is Map ? d.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  /// Current user full info (web boot API: uc/user/infocurr)
  static Future<Map<String, dynamic>> infocurr() async {
    final r = await _get(Uri.parse(lutBase + 'uc/user/infocurr'),
        headers: lutHeaders());
    final m = await _json(r);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = m['data'];
    return d is Map ? d.cast<String, dynamic>() : const {};
  }

  /// Save profile (official: POST apis/user/modify)
  static Future<void> modifyUser({
    String? nickName,
    String? tribeRolePosition,
    String? tribeRoleLike,
    int? gender,
  }) async {
    final body = <String, dynamic>{};
    if (nickName != null) body['nickName'] = nickName;
    if (tribeRolePosition != null) body['tribeRolePosition'] = tribeRolePosition;
    if (tribeRoleLike != null) body['tribeRoleLike'] = tribeRoleLike;
    if (gender != null) body['gender'] = gender;
    final m = await lutPost('apis/user/modify', body);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
  }

  /// Featured global activity (official HomeActivityFrag -> apis/global/activity/top)
  static Future<Map<String, dynamic>> globalTop() async {
    if (s.schoolCode.isEmpty) return const {};
    final r = await http
        .get(Uri.parse(lutBase + 'apis/global/activity/top?sid=' + s.schoolCode),
            headers: lutHeaders());
    final m = await _json(r);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') return const {};
    final d = (m['data'] as Map?) ?? const {};
    final g = (d['globalActivity'] as Map?) ?? const {};
    return g.cast<String, dynamic>();
  }

  /// Global token-expired handler (set by main.dart).
  static void Function(String msg)? onAuthLost;

  static DateTime _lastAuthFire = DateTime.fromMillisecondsSinceEpoch(0);

  static void _fireAuthLost(String msg) {
    // throttle: burst of 401s from parallel requests must not spam
    final now = DateTime.now();
    if (now.difference(_lastAuthFire) < const Duration(seconds: 3)) return;
    _lastAuthFire = now;
    final h = onAuthLost;
    if (h != null) h(msg);
  }

  /// Lightweight auth check (returns false if token invalid/expired).
  static Future<bool> ping() async {
    try {
      final m = await _get(Uri.parse(lutBase + 'uc/user/infocurr'),
          headers: lutHeaders());
      final j = await _json(m);
      final c = j['code'] == null ? '' : j['code'].toString();
      return c == '0';
    } catch (_) {
      return false;
    }
  }

  /// 校园生活 — same-school student posts (official: Themes/SchoolWeiboList)
  static Future<List<Map<String, dynamic>>> schoolWeiboList({
    int page = 1,
    int size = 10,
  }) async {
    final m = await legacyPost('Themes', 'SchoolWeiboList',
        {'page': page.toString(), 'size': size.toString()});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') {
      throw Exception(c + ' ' + (m['message'] ?? '').toString());
    }
    final content = m['content'];
    final d = content is Map ? content : const {};
    final list = (d['list'] as List?) ?? const [];
    return list
        .where((e) => e is Map)
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
  }

  // ---------------- activity detail / join / members ----------------

  /// Activity full detail (official: POST apis/activity/info)
  static Future<Map<String, dynamic>> activityInfo(int id) async {
    final m = await lutPost('apis/activity/info', {'id': id});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = m['data'];
    return d is Map ? d.cast<String, dynamic>() : const {};
  }

  /// Join an activity (official: POST apis/activity/join)
  static Future<String> activityJoin(int activityId) async {
    final m = await lutPost('apis/activity/join', {'activityId': activityId});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    return 'ok';
  }

  /// Activity members (official: POST apis/activity/member)
  static Future<Map<String, dynamic>> activityMembers(
      int activityId, {int page = 1, int limit = 20}) async {
    final m = await lutPost('apis/activity/member',
        {'activityId': activityId, 'page': page, 'limit': limit});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    final list = (d['list'] as List?) ?? const [];
    final out = <Map<String, dynamic>>[];
    for (final e in list) {
      if (e is Map) out.add(e.cast<String, dynamic>());
    }
    return {
      'list': out,
      'pageInfo': (d['pageInfo'] is Map) ? (d['pageInfo'] as Map).cast<String, dynamic>() : <String, dynamic>{},
    };
  }

  // ---------------- other user profile ----------------

  /// Other user index (official: GET apis/other/index/{uid})
  static Future<Map<String, dynamic>> otherIndex(String uid) async {
    final r = await _get(
        Uri.parse(lutBase + 'apis/other/index/' + uid),
        headers: lutHeaders());
    final m = await _json(r);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = m['data'];
    return d is Map ? d.cast<String, dynamic>() : const {};
  }

  /// Other user profile (legacy: space/getUserInfo)
  static Future<Map<String, dynamic>> otherUserInfo(String uid) async {
    final m = await legacyPost('space', 'getUserInfo', {'uid': uid});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final c2 = m['content'];
    Map<String, dynamic> ui;
    if (c2 is Map && c2['userInfo'] is Map) {
      ui = (c2['userInfo'] as Map).cast<String, dynamic>();
    } else {
      ui = const {};
    }
    return ui;
  }

  /// Other user posts (legacy: space/getWeibo)
  static Future<List<Map<String, dynamic>>> otherWeibo(String uid,
      {int page = 1}) async {
    final m = await legacyPost('space', 'getWeibo', {'uid': uid, 'page': page.toString()});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final content = m['content'];
    final list = content is List ? content : (content is Map ? (content['list'] ?? const []) : const []);
    final out = <Map<String, dynamic>>[];
    for (final e in (list as List)) {
      if (e is Map) out.add(e.cast<String, dynamic>());
    }
    return out;
  }

  /// Other user activities (official: POST apis/activity/other/activity/list)
  static Future<List<Map<String, dynamic>>> otherActivities(String uid,
      {int page = 1, int limit = 10}) async {
    final m = await lutPost('apis/activity/other/activity/list',
        {'uid': int.tryParse(uid) ?? 0, 'page': page, 'limit': limit});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    final list = (d['list'] as List?) ?? const [];
    final out = <Map<String, dynamic>>[];
    for (final e in list) {
      if (e is Map) out.add(e.cast<String, dynamic>());
    }
    return out;
  }

  /// Other user tribes (official: POST apis/tribe/other/tribe/list)
  static Future<List<Map<String, dynamic>>> otherTribes(String uid,
      {int page = 1, int limit = 20}) async {
    final m = await lutPost('apis/tribe/other/tribe/list',
        {'page': page, 'limit': limit, 'uid': int.tryParse(uid) ?? 0});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    final list = (d['list'] as List?) ?? const [];
    final out = <Map<String, dynamic>>[];
    for (final e in list) {
      if (e is Map) out.add(e.cast<String, dynamic>());
    }
    return out;
  }

  /// Follow (official: GET apis/relations/follow/{uid})
  static Future<void> follow(String uid) async {
    final r = await _get(Uri.parse(lutBase + 'apis/relations/follow/' + uid),
        headers: lutHeaders());
    final m = await _json(r);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  /// Unfollow (official: GET apis/relations/unfollow/{uid})
  static Future<void> unfollow(String uid) async {
    final r = await _get(
        Uri.parse(lutBase + 'apis/relations/unfollow/' + uid),
        headers: lutHeaders());
    final m = await _json(r);
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  // ---------------- square (campus posts) ----------------

  /// National post feed (official: Themes/newestWeiboList)
  static Future<List<Map<String, dynamic>>> nationalWeibo({
    int page = 1,
    int size = 10,
  }) async {
    final m = await legacyPost('Themes', 'newestWeiboList',
        {'page': page.toString(), 'size': size.toString()});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final content = m['content'];
    final d = content is Map ? content : const {};
    final list = (d['list'] as List?) ?? const [];
    final out = <Map<String, dynamic>>[];
    for (final e in list) {
      if (e is Map) out.add(e.cast<String, dynamic>());
    }
    return out;
  }

  /// Post detail (legacy: Themes/weiboContent)
  static Future<Map<String, dynamic>> weiboContent(String weiboId) async {
    final m = await legacyPost('Themes', 'weiboContent', {'weibo_id': weiboId});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final content = m['content'];
    return content is Map ? content.cast<String, dynamic>() : const {};
  }

  /// Post comments (legacy: Themes/weiboCommentList)
  static Future<List<Map<String, dynamic>>> weiboCommentList(String weiboId,
      {int page = 1}) async {
    final m = await legacyPost('Themes', 'weiboCommentList',
        {'weibo_id': weiboId, 'page': page.toString()});
    final c = m['code'] == null ? '' : m['code'].toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final content = m['content'];
    final list = content is List ? content : (content is Map ? (content['list'] ?? const []) : const []);
    final out = <Map<String, dynamic>>[];
    for (final e in (list as List)) {
      if (e is Map) out.add(e.cast<String, dynamic>());
    }
    return out;
  }

  /// Like/unlike a post (legacy: Themes/weiboHeart, status 1=like 2=unlike)
  static Future<bool> weiboHeart(String weiboId, int status) async {
    final m = await legacyPost('Themes', 'weiboHeart',
        {'weibo_id': weiboId, 'status': status.toString()});
    // legacy response: {"status":0|1,"msg":"..."} or {"code":0,...}
    final st = m['status'];
    final code = m['code'];
    if (st != null) return st.toString() == '1';
    if (code != null) return code.toString() == '0';
    return false;
  }

  /// Post a comment (legacy: Themes/doWeiboComment)
  static Future<bool> doWeiboComment(
      String weiboId, String content) async {
    final m = await legacyPost('Themes', 'doWeiboComment', {
      'weibo_id': weiboId,
      'content': content,
      'reply_comment_id': '0',
      'transpond': '0',
      'isHide': '0',
      'from': '2',
      'is_vote_comment': '0',
    });
    final code = m['code'];
    if (code != null) return code.toString() == '0';
    final st = m['status'];
    return st != null && st.toString() == '1';
  }

  /// Publish a new post (legacy: Statuses/publish).
  /// [pics] = uploaded picIds (official joins them with ';')
  static Future<bool> publishWeibo(String content,
      {List<String> pics = const []}) async {
    final m = await legacyPost('Statuses', 'publish', {
      'content': content,
      'from': '2',
      'isHide': '0',
      'visible': '1',
      'pic': pics.join(';'),
    });
    final code = m['code'];
    if (code != null) return code.toString() == '0';
    final st = m['status'];
    return st != null && st.toString() == '1';
  }

  /// Upload post images (legacy: Statuses/uploadpics, multipart) -> picIds
  static Future<List<String>> uploadPics(
      List<({String name, Uint8List bytes})> files) async {
    final req = http.MultipartRequest(
        'POST',
        Uri.parse('$legacyBase/index.php?app=api&mod=Statuses&act=uploadpics'));
    req.headers['User-Agent'] = ua;
    if (s.oauthToken.isNotEmpty) req.fields['oauth_token'] = s.oauthToken;
    if (s.oauthSecret.isNotEmpty) {
      req.fields['oauth_token_secret'] = s.oauthSecret;
    }
    for (final f in files) {
      req.files.add(http.MultipartFile.fromBytes(
          'image' + f.name, f.bytes, filename: 'img.png'));
    }
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    final r = await http.Response.fromStream(streamed);
    final t = utf8.decode(r.bodyBytes, allowMalformed: true);
    final m = (t.isEmpty
        ? <String, dynamic>{}
        : (jsonDecode(t) as Map<String, dynamic>));
    final content = (m['content'] as List?) ?? const [];
    final ids = <String>[];
    for (final e in content) {
      if (e is Map) {
        final id = (e['picId'] ?? e['picid'] ?? '').toString();
        if (id.isNotEmpty) ids.add(id);
      }
    }
    if (ids.isEmpty && files.isNotEmpty) {
      throw Exception((m['message'] ?? '图片上传失败').toString());
    }
    return ids;
  }

  /// Delete one of my posts (legacy: Themes/doDelWeibo).
  /// Server answers {"status":1,"msg":"删除成功"} — no code field.
  static Future<bool> deleteWeibo(String weiboId) async {
    final m = await legacyPost('Themes', 'doDelWeibo', {'weibo_id': weiboId});
    final code = m['code']?.toString() ?? '';
    final status = m['status']?.toString() ?? '';
    if (code == '0' || code == '1' || status == '1') return true;
    throw Exception((m['msg'] ?? m['message'] ?? '删除失败').toString() +
        ' (code ' + code + ')');
  }

  /// Pending event lists (official legacy: Event/myCanSignInEventList /
  /// myCanSignOutEventList / myCanEvaluateEventList) -> Event maps
  static Future<List<Map<String, dynamic>>> pendingEvents(String type,
      {int page = 1}) async {
    // Official MineActivity pending lists are LUT activities (official:
    // LutActivityInterface.getSignInTodo/getSignOutTodo/getEvaluateTodo ->
    // apis/todo/{signInTodo,signOutTodo,evaluate} -> List<ActivityInfoEntity>).
    // The legacy Event/myCanSign*EventList endpoints return a different
    // (usually empty) set and must NOT be used for these lists.
    const acts = {
      'can_sign_in': 'signInTodo',
      'can_sign_out': 'signOutTodo',
      'can_evaluate': 'evaluate',
    };
    final m = await lutPost('apis/todo/' + acts[type]!, {'page': page, 'limit': 20});
    final code = (m['code'] ?? '').toString();
    if (code != '0') {
      throw Exception(code + ' ' + (m['message'] ?? '').toString());
    }
    final d = (m['data'] as Map?) ?? const {};
    final list = (d['list'] as List?) ?? const [];
    final out = <Map<String, dynamic>>[];
    for (final e in list) {
      if (e is Map) out.add(e.cast<String, dynamic>());
    }
    return out;
  }

  /// Legacy event detail (official legacy: Event/event) - fallback when the
  /// LUT activity/info does not know the id
  static Future<Map<String, dynamic>> legacyEventDetail(String id) async {
    final m = await legacyPost('Event', 'event', {'id': id});
    dynamic d = m['content'] ?? m['data'];
    if (d is Map) return d.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  // ================= 消息中心 (MessageAct / SchoolMsgAct / SysMsgAct) =============

  /// 未读总数 — 官方 MessageAct/ap is/msg/all -> data.count
  static Future<int> msgUnreadAll() async {
    try {
      final r =
          await _get(Uri.parse(lutBase + 'apis/msg/all'), headers: lutHeaders());
      final m = await _json(r);
      return _countOf(m);
    } catch (_) {
      return 0;
    }
  }

  /// 系统消息未读数 — 官方 apis/msg/notify/count -> data.count
  static Future<int> msgUnreadSys() async {
    try {
      final r = await _get(Uri.parse(lutBase + 'apis/msg/notify/count'),
          headers: lutHeaders());
      final m = await _json(r);
      return _countOf(m);
    } catch (_) {
      return 0;
    }
  }

  static int _countOf(Map<String, dynamic> m) {
    final d = (m['data'] as Map?) ?? const {};
    return int.tryParse((d['count'] ?? 0).toString()) ?? 0;
  }

  /// 校内通知 — 官方 SchoolMsgFrag: apis/msg/list {type,page,limit:20}
  /// type: 1 学校发文 / 2 学校通知 / 3 院系通知 / 4 其他
  /// 注意：列表字段是 msgList（不是 list）
  static Future<Map<String, dynamic>> schoolMsgList(int type,
      {int page = 1}) async {
    final m = await lutPost(
        'apis/msg/list', {'type': type, 'page': page, 'limit': 20});
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    final raw = (d['msgList'] as List?) ?? (d['list'] as List?) ?? const [];
    return {
      'list': raw
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList(),
      'pageInfo': (d['pageInfo'] as Map?)?.cast<String, dynamic>() ?? const {},
    };
  }

  /// 校内通知详情 — 官方 apis/msg/detail/{id}
  static Future<Map<String, dynamic>> schoolMsgDetail(String id) async {
    final r = await _get(Uri.parse(lutBase + 'apis/msg/detail/' + id),
        headers: lutHeaders());
    final m = await _json(r);
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    return d.cast<String, dynamic>();
  }

  /// 系统消息 — 官方 SysMsgAct: apis/msg/notify/list {page,limit:20}
  static Future<Map<String, dynamic>> sysMsgList({int page = 1}) async {
    final m = await lutPost(
        'apis/msg/notify/list', {'page': page, 'limit': 20});
    return _listPage(m);
  }

  /// 统一消息流：系统通知 + 校内通知合并成一条时间线。
  ///
  /// 实测：`apis/msg/notify/list` 返回 {list, pageInfo}（系统通知）；
  /// `apis/msg/list` 不带 type 时返回全部校内通知（{msgList, pageInfo}）。
  /// 系统通知没有 id 字段，用 code+createdAt+title 做稳定指纹当已读键。
  static Future<Map<String, dynamic>> msgFeed(
      {int page = 1, int limit = 20}) async {
    final results = await Future.wait([
      lutPost('apis/msg/notify/list', {'page': page, 'limit': limit}),
      lutPost('apis/msg/list', {'page': page, 'limit': limit}),
    ]);
    final out = <Map<String, dynamic>>[];
    var hasMore = false;

    // --- 系统通知 ---
    final sys = results[0];
    if ((sys['code'] ?? '').toString() == '0') {
      final d = (sys['data'] as Map?) ?? const {};
      for (final e in ((d['list'] as List?) ?? const [])) {
        if (e is! Map) continue;
        final m = e.cast<String, dynamic>();
        final code = (m['code'] ?? '').toString();
        final time = (m['createdAt'] ?? '').toString();
        final title = (m['title'] ?? '').toString();
        out.add({
          'key': 'sys:' + code + ':' + time + ':' + title,
          'kind': 'sys',
          'code': code,
          'title': title,
          'content': (m['content'] ?? '').toString(),
          'time': time,
          'jumpUrl': (m['jumpUrl'] ?? '').toString(),
          'jumpType': (m['jumpType'] ?? '').toString(),
          'jumpId': (m['jumpId'] ?? '').toString(),
          // 实测：notify/count=0 时 159 条全部 isRead=2，所以 2=已读、1=未读
          'serverRead': (m['isRead'] ?? 0).toString() != '1',
        });
      }
      final pi = (d['pageInfo'] as Map?) ?? const {};
      final cur = int.tryParse((pi['page'] ?? 1).toString()) ?? 1;
      final total = int.tryParse((pi['total'] ?? 1).toString()) ?? 1;
      if (cur < total) hasMore = true;
    }

    // --- 校内通知 ---
    final sch = results[1];
    if ((sch['code'] ?? '').toString() == '0') {
      final d = (sch['data'] as Map?) ?? const {};
      final raw = (d['msgList'] as List?) ?? (d['list'] as List?) ?? const [];
      for (final e in raw) {
        if (e is! Map) continue;
        final m = e.cast<String, dynamic>();
        final id = (m['id'] ?? '').toString();
        final time = (m['updatedAt'] ?? m['createdAt'] ?? '').toString();
        out.add({
          'key': 'sch:' + (id.isEmpty ? (m['title'] ?? '').toString() + time : id),
          'kind': 'school',
          'code': 'school_' + (m['type'] ?? '0').toString(),
          'title': (m['title'] ?? '').toString(),
          'content': (m['content'] ?? m['shortX'] ?? '').toString(),
          'time': time,
          'schoolId': id,
          'serverRead': false,
        });
      }
      final pi = (d['pageInfo'] as Map?) ?? const {};
      final cur = int.tryParse((pi['page'] ?? 1).toString()) ?? 1;
      final total = int.tryParse((pi['total'] ?? 1).toString()) ?? 1;
      if (cur < total) hasMore = true;
    }

    out.sort((a, b) =>
        (b['time'] as String).compareTo(a['time'] as String));
    return {'list': out, 'more': hasMore};
  }

  /// 我管理的活动 — 官方 ActivityManageAct: apis/myManageEvent/list
  /// {page, limit:20, type}；type 0 全部 / 1 待审核 / 2 未开始 /
  /// 3 进行中 / 4 待完结 / 5 已完结
  static Future<Map<String, dynamic>> myManageEvents(
      {int type = 0, int page = 1}) async {
    return _listPage(await lutPost('apis/myManageEvent/list', {
      'page': page,
      'limit': 20,
      'type': type,
    }));
  }

  /// 待办面板 — 官方 apis/todo/list
  /// -> {event:[{name,value,count,id,url}], tribe:[...], apply:[...]}
  /// event 的 value 是事件键(event1 待签到 / event2 待签退 / event3 待评价)，
  /// 整个面板由服务端驱动，前端不要自己推导。
  static Future<Map<String, dynamic>> todoPanel() async {
    final m = await lutPost('apis/todo/list', {});
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    List<Map<String, dynamic>> rect(List? l) => (l ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    return {
      'event': rect(d['event'] as List?),
      'tribe': rect(d['tribe'] as List?),
      'apply': rect(d['apply'] as List?),
    };
  }

  // ============ 我的活动附加：收藏 / 评价 / 成员 / 公告 / 签到 ============

  /// 取消报名 — 官方 ActivityDetailAct.cancelActivity: apis/activity/cancel {activityId}
  static Future<String> activityCancel(int activityId) async {
    final m = await lutPost('apis/activity/cancel', {'activityId': activityId});
    _ok(m);
    return (m['message'] ?? '已取消报名').toString();
  }

  /// 取消待审核的报名申请（需填理由）— apis/activity/cancel/apply {activityId, reason}
  static Future<String> activityCancelApply(int activityId,
      {String reason = ''}) async {
    final m = await lutPost('apis/activity/cancel/apply',
        {'activityId': activityId, 'reason': reason});
    _ok(m);
    return (m['message'] ?? '已取消申请').toString();
  }

  /// 我的收藏 — 官方 GET apis/activity/collect/list?page&limit (QueryMap)
  static Future<Map<String, dynamic>> collectList({int page = 1}) async {
    final r = await _get(
        Uri.parse(lutBase + 'apis/activity/collect/list?page=$page&limit=20'),
        headers: lutHeaders());
    return _listPage(await _json(r));
  }

  /// 已评价 — 官方 CompleteEvaluateFrag: apis/activity/has-evaluate {page,limit}
  static Future<Map<String, dynamic>> hasEvaluateList({int page = 1}) async {
    final m = await lutPost('apis/activity/has-evaluate',
        {'page': page, 'limit': 20});
    return _listPage(m);
  }

  /// 活动评价列表 — 官方 apis/activity/evaluate/list {activityId,page,level,limit}
  static Future<Map<String, dynamic>> evaluateList(int activityId,
      {int page = 1, int level = 0}) async {
    final m = await lutPost('apis/activity/evaluate/list', {
      'activityId': activityId,
      'page': page,
      'level': level,
      'limit': 20,
    });
    return _listPage(m);
  }

  /// 活动公告 — 官方 apis/activity/news/list {activityId,page,limit}
  static Future<Map<String, dynamic>> activityNoticeList(int activityId,
      {int page = 1}) async {
    final m = await lutPost('apis/activity/news/list',
        {'activityId': activityId, 'page': page, 'limit': 20});
    return _listPage(m);
  }

  /// 签到结果 — 官方 apis/activity/sign/result {activityId}
  /// -> {isSignIn, signInTime, signInAddress, isSignOut, signOutTime,
  ///     isMidSign, midSignList, multiSign, multiSignCount, ...}
  static Future<Map<String, dynamic>> signResult(int activityId) async {
    final m = await lutPost('apis/activity/sign/result', {
      'activityId': activityId,
    });
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    return d.cast<String, dynamic>();
  }

  /// 收藏/取消收藏 — 官方 apis/activity/collect/{add,del} {activityId:long}
  static Future<void> collectAdd(int activityId) async {
    final m = await lutPost('apis/activity/collect/add', {
      'activityId': activityId,
    });
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  static Future<void> collectDel(int activityId) async {
    final m = await lutPost('apis/activity/collect/del', {
      'activityId': activityId,
    });
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  /// 绑定手机号 — 官方 ModificationPhoneAct: apis/personal/bind/phone {phone,code}
  static Future<void> bindPhone(String phone, String code) async {
    final m = await lutPost('apis/personal/bind/phone', {
      'phone': phone,
      'code': code,
    });
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  /// 短信验证码（绑定手机用）— 官方 apis/personal/send/code {type:2, phone}
  static Future<void> sendBindCode(String phone) async {
    final m = await lutPost('apis/personal/send/code', {
      'type': 2,
      'phone': phone,
    });
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  /// 修改密码 — 官方 ModificationPwdAct / apis/user/reset-passwd
  /// {originPassword, password, confirmPassword}
  static Future<void> resetPwd(String origin, String pwd, String confirm) async {
    final m = await lutPost('apis/user/reset-passwd', {
      'originPassword': origin,
      'password': pwd,
      'confirmPassword': confirm,
    });
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  /// 定位签到 — 官方 ActivitySignGpsAct: apis/activity/signInGps
  /// {activityId, signInAddress, signInRemark?}（服务端不要求经纬度）
  static Future<String> signInGps(int activityId, String address,
      {String remark = ''}) async {
    final m = await lutPost('apis/activity/signInGps', {
      'activityId': activityId,
      'signInAddress': address,
      if (remark.isNotEmpty) 'signInRemark': remark,
    });
    _ok(m);
    return (m['message'] ?? '签到成功').toString();
  }

  /// 定位签退 — apis/activity/signOutGps（字段与签到一致）
  static Future<String> signOutGps(int activityId, String address,
      {String remark = ''}) async {
    final m = await lutPost('apis/activity/signOutGps', {
      'activityId': activityId,
      'signInAddress': address,
      if (remark.isNotEmpty) 'signInRemark': remark,
    });
    _ok(m);
    return (m['message'] ?? '签退成功').toString();
  }

  /// 扫码签到 —— 官方 ScanActivity: GET apis/activity/signIn/activity/code
  /// 二维码格式 xyhui://activity/{activityId}/{timestamp}，
  /// 查询参数 activityId / timestamp / signInAddress / longitude / latitude。
  static Future<String> signInByCode(int activityId, String code,
      {String address = '', double? lng, double? lat}) async {
    final q = <String, String>{
      'activityId': activityId.toString(),
      'timestamp': code,
      if (address.isNotEmpty) 'signInAddress': address,
      'longitude': (lng ?? 0).toString(),
      'latitude': (lat ?? 0).toString(),
    };
    final path = 'apis/activity/signIn/activity/code?' +
        q.entries
            .map((e) =>
                Uri.encodeQueryComponent(e.key) +
                '=' +
                Uri.encodeQueryComponent(e.value))
            .join('&');
    final r = await _get(Uri.parse(lutBase + path), headers: lutHeaders());
    final m = await _json(r);
    _ok(m);
    return (m['message'] ?? '签到成功').toString();
  }

  /// 扫码签退 —— GET apis/activity/signOut/activity/code
  static Future<String> signOutByCode(int activityId, String code,
      {String address = '', double? lng, double? lat}) async {
    final q = <String, String>{
      'activityId': activityId.toString(),
      'timestamp': code,
      if (address.isNotEmpty) 'signInAddress': address,
      'longitude': (lng ?? 0).toString(),
      'latitude': (lat ?? 0).toString(),
    };
    final path = 'apis/activity/signOut/activity/code?' +
        q.entries
            .map((e) =>
                Uri.encodeQueryComponent(e.key) +
                '=' +
                Uri.encodeQueryComponent(e.value))
            .join('&');
    final r = await _get(Uri.parse(lutBase + path), headers: lutHeaders());
    final m = await _json(r);
    _ok(m);
    return (m['message'] ?? '签退成功').toString();
  }

  /// 删除我的评价 — 官方 GET activity/evaluate/delete/{evaluateId}
  static Future<void> deleteEvaluate(String evaluateId) async {
    final r = await _get(
        Uri.parse(lutBase + 'activity/evaluate/delete/' + evaluateId),
        headers: lutHeaders());
    final m = await _json(r);
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  /// 通用列表响应归一 -> {list:[...], pageInfo:{...}}
  /// 统一 code 校验：非 0 抛异常
  static void _ok(Map<String, dynamic> m) {
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
  }

  static Map<String, dynamic> _listPage(Map<String, dynamic> m) {
    final c = (m['code'] ?? '').toString();
    if (c != '0') throw Exception(c + ' ' + (m['message'] ?? '').toString());
    final d = (m['data'] as Map?) ?? const {};
    final raw = (d['list'] as List?) ?? const [];
    return {
      'list': raw
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList(),
      'pageInfo': (d['pageInfo'] as Map?)?.cast<String, dynamic>() ?? const {},
    };
  }
}

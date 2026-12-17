import 'dart:async';

import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_appearance.dart';
import 'ui_home.dart';

class LoginFlow extends StatefulWidget {
  const LoginFlow({super.key});

  @override
  State<LoginFlow> createState() => _LoginFlowState();
}

class _LoginFlowState extends State<LoginFlow> {
  bool _schoolReady = false;

  @override
  void initState() {
    super.initState();
    _schoolReady = Api.s.schoolGoId.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    if (!_schoolReady) {
      return SchoolPickScreen(
          onPicked: (School sc) async {
            await Api.pickSchool(sc);
            if (mounted) setState(() => _schoolReady = true);
          });
    }
    return LoginScreen();
  }
}

// ---------------------------------------------------------------- school

class SchoolPickScreen extends StatefulWidget {
  final void Function(School) onPicked;
  const SchoolPickScreen({super.key, required this.onPicked});

  @override
  State<SchoolPickScreen> createState() => _SchoolPickScreenState();
}

class _SchoolPickScreenState extends State<SchoolPickScreen> {
  List<School> _all = [];
  List<School> _shown = [];
  bool _loading = true;
  String? _err;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await Api.schoolList();
      if (!mounted) return;
      setState(() {
        _all = list;
        _shown = list;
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
  }

  void _filter(String t) {
    final q = t.trim();
    setState(() {
      _shown = q.isEmpty ? _all : _all.where((s) => s.name.contains(q)).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('选择学校'), centerTitle: true),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: Text('选择你的学校',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text('学校决定登录的 sid，选错会登录失败',
                    style: TextStyle(color: Colors.grey, fontSize: 12))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _q,
                onChanged: _filter,
                decoration: const InputDecoration(
                  hintText: '搜索学校名称',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _err != null
                      ? Center(
                          child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_err!,
                                      style:
                                          const TextStyle(color: Colors.red)),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                      onPressed: _load,
                                      child: const Text('重试')),
                                ],
                              ),
                            ))
                      : ListView.separated(
                          itemCount: _shown.length,
                          separatorBuilder: (c, i) =>
                              const Divider(height: 1),
                          itemBuilder: (c, i) {
                            final s = _shown[i];
                            return ListTile(
                              title: Text(s.name),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => widget.onPicked(s),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- login

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _account = TextEditingController();
  final _pwd = TextEditingController();
  bool _busy = false;
  bool _showPwd = false;
  String? _err;

  @override
  void dispose() {
    _account.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _doLogin() async {
    final acc = _account.text.trim();
    final pwd = _pwd.text;
    if (acc.isEmpty || pwd.isEmpty) {
      setState(() => _err = '请输入账号和密码');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final lr = await Api.loginAccount(acc, pwd);
      if (!lr.done) {
        await _showSms(lr);
        return;
      }
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (r) => false);
      }
    } catch (e) {
      setState(() => _err = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(Appearance.instance.appName), centerTitle: true),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              // 品牌区：反色后的 PU 标志
              Center(
                child: Column(children: [
                  ClipOval(
                    child: Image.asset('assets/brand/pu_lite_logo.png',
                        width: 84, height: 84, fit: BoxFit.cover),
                  ),
                  const SizedBox(height: 10),
                  Text(Appearance.instance.appName,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text('轻量 · 无广告 · 第二课堂',
                      style: TextStyle(
                          fontSize: 11.5, color: Colors.grey.shade600)),
                ]),
              ),
              const SizedBox(height: 20),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _pickSchool(),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: '学校',
                    suffixIcon: Icon(Icons.refresh),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  child: Text(Api.s.schoolName,
                      style: const TextStyle(fontSize: 15)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _account,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(
                  labelText: '账号（学号 / 手机号）',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _pwd,
                obscureText: !_showPwd,
                style: const TextStyle(fontSize: 15),
                onSubmitted: (_) => _doLogin(),
                decoration: InputDecoration(
                  labelText: '密码',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(_showPwd ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _showPwd = !_showPwd),
                  ),
                ),
              ),
              if (_err != null)
                Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(_err!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 13))),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: _busy ? null : _doLogin,
                  child: _busy
                      ? const CircularProgressIndicator(strokeWidth: 2)
                      : const Text('登 录'),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                  '轻量无广告版 · 数据仅存在本机\n协议与官方一致（device=pu_app）',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSms(LoginResult lr) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => SmsCheckDialog(
            phone: lr.checkPhone,
            username: lr.checkUsername,
            sid: lr.checkSid));
    if (ok == true && mounted) {
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()), (r) => false);
    }
  }

  Future<void> _pickSchool() async {
    final sc = await showDialog<School>(
      context: context,
      builder: (_) => SchoolPickerDialog(),
    );
    if (sc != null && mounted) {
      await Api.pickSchool(sc);
      setState(() {});
    }
  }
}

class SchoolPickerDialog extends StatefulWidget {
  @override
  State<SchoolPickerDialog> createState() => _SchoolPickerDialogState();
}

class _SchoolPickerDialogState extends State<SchoolPickerDialog> {
  List<School> _all = [];
  List<School> _shown = [];
  bool _loading = true;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Api.schoolList();
      if (!mounted) return;
      setState(() {
        _all = list;
        _shown = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('选择学校'),
      content: SizedBox(
        width: 320,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _q,
              onChanged: (t) {
                final q = t.trim();
                setState(() {
                  _shown = q.isEmpty
                      ? _all
                      : _all.where((s) => s.name.contains(q)).toList();
                });
              },
              decoration: const InputDecoration(
                  hintText: '搜索学校',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.separated(
                      itemCount: _shown.length,
                      separatorBuilder: (c, i) => const Divider(height: 1),
                      itemBuilder: (c, i) {
                        final s = _shown[i];
                        return ListTile(
                          dense: true,
                          title: Text(s.name,
                              style: const TextStyle(fontSize: 14)),
                          onTap: () => Navigator.of(context).pop(s),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class SmsCheckDialog extends StatefulWidget {
  final String phone;
  final String username;
  final String sid;
  const SmsCheckDialog({super.key, required this.phone, required this.username, required this.sid});

  @override
  State<SmsCheckDialog> createState() => _SmsCheckDialogState();
}

class _SmsCheckDialogState extends State<SmsCheckDialog> {
  final _code = TextEditingController();
  int _countdown = 0;
  Timer? _timer;
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_countdown > 0) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await Api.sendVerifyCode(widget.phone);
      setState(() => _countdown = 60);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() {
          if (_countdown > 0) {
            _countdown = _countdown - 1;
          } else {
            t.cancel();
          }
        });
      });
    } catch (e) {
      setState(() => _err = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final c = _code.text.trim();
    if (c.isEmpty) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await Api.loginPhoneCode(widget.phone, c,
          username: widget.username, sid: widget.sid);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _err = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('短信验证'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('验证码将发送至您绑定的尾号 ' + (widget.phone.length > 4 ? widget.phone.substring(widget.phone.length - 4) : widget.phone) + ' 的手机号',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: '验证码',
                        isDense: true,
                        border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy || _countdown > 0 ? null : _send,
                  child: Text(_countdown > 0 ? _countdown.toString() + 's' : '获取验证码'),
                ),
              ],
            ),
            if (_err != null)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_err!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                      maxLines: 3)),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                onPressed: _busy ? null : _verify,
                child: _busy
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : const Text('验证并登录'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


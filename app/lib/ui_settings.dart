import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'ui_appearance.dart';
import 'ui_login.dart';
import 'ui_privacy.dart';
import 'ui_wallpaper.dart';
import 'ui_settings_surface.dart';
import 'lib_appearance.dart';

/// 设置 — 对应官方 LutSettingAct / AccountSecurityAct / ModificationPwdAct
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Api.s;
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: SettingsSurface(child: ListView(children: [
        const SizedBox(height: 8),
        _tile(context, Icons.person_outline, '账号安全', '手机号 / 密码',
            () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AccountSecurityPage()))),
        _tile(context, Icons.lock_outline, '修改密码', '定期更换更安全',
            () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const ChangePasswordPage()))),
        const Divider(height: 20),
        _tile(context, Icons.wallpaper, '自定义壁纸', '壁纸 / 遮罩 / 卡片透明度 / 模糊',
            () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const WallpaperPage()))),
        _tile(context, Icons.palette_outlined, '主题颜色', '标准色 / 自定义颜色',
            () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const ThemeColorPage()))),
        _tile(context, Icons.apps_outlined, '应用图标与名称', '桌面图标 / 显示名称',
            () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AppIdentityPage()))),
        _tile(context, Icons.privacy_tip_outlined, '隐私与使用说明', '账号数据与相机权限',
            () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const PrivacyPage()))),
        _tile(context, Icons.info_outline, '关于', '${Appearance.instance.appName} v1.2.4',
            () => showAboutDialog(
                  context: context,
                  applicationName: Appearance.instance.appName,
                  applicationVersion: 'v1.2.4（对齐官方 7.1.39）',
                  children: const [
                    Text('基于公开协议复刻的轻量客户端，'
                        '数据全部来自 PocketUni 官方服务端。'),
                  ],
                )),
        const Divider(height: 20),
        _tile(context, Icons.badge_outlined, '当前账号',
            s.userName.isEmpty ? '--' : s.userName, () {}),
        _tile(context, Icons.school_outlined, '学校',
            s.schoolName.isEmpty ? '--' : s.schoolName, () {}),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('退出登录'),
                    content: const Text('确定要退出当前账号吗？'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          child: const Text('取消')),
                      ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: const Text('退出')),
                    ],
                  ),
                );
                if (ok != true) return;
                await Api.s.clear();
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginFlow()),
                    (r) => false);
              },
              style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red)),
              child: const Text('退出登录'),
            ),
          ),
        ),
        const SizedBox(height: 30),
      ])),
    );
  }

  Widget _tile(BuildContext c, IconData icon, String title, String sub,
      VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: kPrimary),
      title: Text(title, style: const TextStyle(fontSize: 14)),
      subtitle: Text(sub,
          style: const TextStyle(fontSize: 12, color: Colors.grey)),
      trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
      onTap: onTap,
    );
  }
}

/// 账号安全 —— 官方 AccountSecurityAct
class AccountSecurityPage extends StatelessWidget {
  const AccountSecurityPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('账号安全')),
      body: SettingsSurface(child: ListView(children: [
        ListTile(
          leading: Icon(Icons.phone_android, color: kPrimary),
          title: const Text('手机号', style: TextStyle(fontSize: 14)),
          subtitle: const Text('用于短信验证登录',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const BindPhonePage())),
        ),
        ListTile(
          leading: Icon(Icons.lock_outline, color: kPrimary),
          title: const Text('登录密码', style: TextStyle(fontSize: 14)),
          subtitle: const Text('建议每 6 个月更换一次',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const ChangePasswordPage())),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text('账号：${Api.s.userName}\n学校：${Api.s.schoolName}',
              style: const TextStyle(fontSize: 12, color: Colors.grey, height: 1.7)),
        ),
      ])),
    );
  }
}

/// 修改密码 —— 官方 ModificationPwdAct（originPassword/password/confirmPassword）
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final o = _old.text.trim();
    final n = _new.text.trim();
    final c = _confirm.text.trim();
    if (o.isEmpty) return _toast('请输入原始密码');
    if (n.isEmpty) return _toast('请输入新密码');
    if (n.length < 6 || n.length > 16) return _toast('新密码需 6-16 位');
    if (n != c) return _toast('两次密码不一致');
    if (o == n) return _toast('新密码不能与原始密码相同');
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await Api.resetPwd(o, n, c);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('密码已修改，请重新登录')));
      await Api.s.clear();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginFlow()), (r) => false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _toast(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('修改密码')),
      body: SettingsSurface(child: ListView(padding: const EdgeInsets.all(16), children: [
        _field(_old, '原始密码'),
        const SizedBox(height: 12),
        _field(_new, '新密码（6-16 位）'),
        const SizedBox(height: 12),
        _field(_confirm, '确认新密码'),
        if (_err != null) ...[
          const SizedBox(height: 12),
          Text(_err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
        ],
        const SizedBox(height: 24),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('确认修改'),
          ),
        ),
        const SizedBox(height: 16),
        const Text('修改成功后当前设备会退出登录，请用新密码重新登录。',
            style: TextStyle(fontSize: 12, color: Colors.grey)),
      ])),
    );
  }

  Widget _field(TextEditingController c, String hint) {
    return TextField(
      controller: c,
      obscureText: true,
      maxLength: 16,
      decoration: InputDecoration(
          border: const OutlineInputBorder(),
          hintText: hint,
          counterText: ''),
      style: const TextStyle(fontSize: 14),
    );
  }
}

/// 绑定/更换手机号 —— 官方 ModificationPhoneAct（uc/user/send-code + uc/user/bind）
class BindPhonePage extends StatefulWidget {
  const BindPhonePage({super.key});

  @override
  State<BindPhonePage> createState() => _BindPhonePageState();
}

class _BindPhonePageState extends State<BindPhonePage> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  int _countdown = 0;
  String? _err;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final p = _phone.text.trim();
    if (p.length != 11 || !p.startsWith('1')) return _toast('请输入正确的手机号');
    try {
      await Api.sendBindCode(p);
      _toast('验证码已发送');
      setState(() => _countdown = 60);
      while (_countdown > 0 && mounted) {
        await Future.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        setState(() => _countdown--);
      }
    } catch (e) {
      _toast('发送失败：$e');
    }
  }

  Future<void> _bind() async {
    final p = _phone.text.trim();
    final c = _code.text.trim();
    if (p.length != 11) return _toast('请输入正确的手机号');
    if (c.isEmpty) return _toast('请输入验证码');
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await Api.bindPhone(p, c);
      if (!mounted) return;
      _toast('手机号绑定成功');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _err = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _toast(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('绑定手机号')),
      body: SettingsSurface(child: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          maxLength: 11,
          decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '手机号',
              counterText: ''),
          style: const TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '短信验证码',
                  counterText: ''),
              style: const TextStyle(fontSize: 14),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: _countdown > 0 ? null : _send,
              child: Text(_countdown > 0 ? '${_countdown}s' : '获取验证码'),
            ),
          ),
        ]),
        if (_err != null) ...[
          const SizedBox(height: 12),
          Text(_err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
        ],
        const SizedBox(height: 24),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _busy ? null : _bind,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('确认绑定'),
          ),
        ),
      ])),
    );
  }
}

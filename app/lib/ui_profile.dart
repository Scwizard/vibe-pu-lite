import 'package:flutter/material.dart';

import 'lib_api.dart';
import 'lib_appearance.dart';

/// 个人资料编辑 (official: POST apis/user/modify)
class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key});

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  final _nick = TextEditingController();
  final _pos = TextEditingController();
  final _like = TextEditingController();
  int _gender = 1;
  bool _loading = true;
  bool _saving = false;
  // originals for diff-based save (only changed fields are submitted)
  String _origNick = '';
  String _origPos = '';
  String _origLike = '';
  int _origGender = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nick.dispose();
    _pos.dispose();
    _like.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final info = await Api.infocurr();
      if (!mounted) return;
      setState(() {
        _nick.text = (info['nickname'] ?? '').toString();
        _pos.text = (info['tribeRolePosition'] ?? '').toString();
        _like.text = (info['tribeRoleLike'] ?? '').toString();
        _gender = int.tryParse((info['gender'] ?? '1').toString()) ?? 1;
        _origNick = _nick.text;
        _origPos = _pos.text;
        _origLike = _like.text;
        _origGender = _gender;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final nick = _nick.text.trim();
    final pos = _pos.text.trim();
    final like = _like.text.trim();
    final changed = nick != _origNick ||
        pos != _origPos ||
        like != _origLike ||
        _gender != _origGender;
    if (!changed) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('没有修改任何内容')));
      return;
    }
    setState(() => _saving = true);
    try {
      await Api.modifyUser(
          nickName: nick == _origNick ? null : nick,
          tribeRolePosition: pos == _origPos ? null : pos,
          tribeRoleLike: like == _origLike ? null : like,
          gender: _gender == _origGender ? null : _gender);
      if (!mounted) return;
      setState(() => _saving = false);
      showDialog(
          context: context,
          builder: (_) => AlertDialog(
                title: const Text('保存成功'),
                content: const Text('个人资料已更新'),
                actions: [
                  TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).pop();
                      },
                      child: const Text('关闭')),
                ],
              ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('保存失败: ' + e.toString())));
    }
  }

  Widget _field(String label, TextEditingController c, String hint) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
        const SizedBox(height: 6),
        TextField(
            controller: c,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                filled: true,
                fillColor: kSurface,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(title: const Text('个人资料')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(children: [
              const SizedBox(height: 10),
              Center(
                child: Column(children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: Colors.white,
                    child: Api.s.avatarUrl.isNotEmpty
                        ? ClipOval(child: Image.network(Api.s.avatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (c, o, s) =>
                                const Icon(Icons.person, size: 40)))
                        : const Icon(Icons.person, size: 40),
                  ),
                  const SizedBox(height: 6),
                  const Text('头像修改暂未开放',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ]),
              ),
              const SizedBox(height: 14),
              _field('昵称', _nick, '输入昵称'),
              _field('部落身份', _pos, '如：社长 / 部长 / 干事'),
              _field('个性签名', _like, '一句话介绍自己'),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('性别',
                          style: TextStyle(fontSize: 13, color: Colors.grey)),
                      const SizedBox(height: 8),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 1, label: Text('男')),
                          ButtonSegment(value: 2, label: Text('女')),
                        ],
                        selected: {_gender},
                        onSelectionChanged: (v) =>
                            setState(() => _gender = v.first),
                      ),
                    ]),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2))
                          : const Text('保存')),
                ),
              ),
              const SizedBox(height: 24),
            ]),
    );
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'lib_api.dart';

/// 活动评价 — official AddEvaluateAct parity:
/// star rating + required text (<=100) + up to 10 optional images.
/// Images go through the official pipeline: picker -> Qiniu (uc/oss/token)
/// -> uc/attach/upload (file ids) -> apis/activity/evaluate/add {pics: ids}.
class EvaluatePage extends StatefulWidget {
  const EvaluatePage({
    super.key,
    required this.activityId,
    this.title = '',
    this.cover = '',
    this.star,
    this.content,
    this.pics = const [],
  });
  final int activityId;
  final String title;
  final String cover;

  /// 编辑模式：传已有星级/内容/图片（官方 CompleteEvaluateAdapter 的「编辑」
  /// 打开的是同一个 AddEvaluateAct，只是预填旧评价）
  final int? star;
  final String? content;
  final List<Map<String, dynamic>> pics;

  bool get isEdit => star != null;

  @override
  State<EvaluatePage> createState() => _EvaluatePageState();
}

class _EvaluatePageState extends State<EvaluatePage> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _text = TextEditingController();
  int _star = 5;
  final List<XFile> _pics = [];
  final List<Map<String, dynamic>> _existing = [];
  bool _submitting = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _star = widget.star ?? 5;
    _text.text = widget.content ?? '';
    _existing.addAll(widget.pics);
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_pics.length + _existing.length >= 10) {
      _toast('最多上传 10 张图片');
      return;
    }
    try {
      final picked = await _picker.pickMultiImage(imageQuality: 80);
      if (picked.isEmpty) return;
      final room = 10 - _pics.length - _existing.length;
      setState(() => _pics.addAll(picked.take(room)));
    } catch (e) {
      _toast('选择图片失败：$e');
    }
  }

  void _toast(String s) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final content = _text.text.trim();
    if (content.isEmpty) {
      _toast('请输入评价内容');
      return;
    }
    setState(() {
      _submitting = true;
      _err = null;
    });
    try {
      // 已有图片的 id 必须原样回传，否则编辑会把旧图删掉
      final pics = <int>[];
      for (final e in _existing) {
        final id = int.tryParse((e['id'] ?? '').toString());
        if (id != null) pics.add(id);
      }
      if (_pics.isNotEmpty) {
        final bytes = <Uint8List>[];
        final names = <String>[];
        for (var i = 0; i < _pics.length; i++) {
          final f = _pics[i];
          final b = await f.readAsBytes();
          final ext = f.path.split('.').last.toLowerCase();
          final ts = DateTime.now().millisecondsSinceEpoch;
          names.add('eval_${ts}_$i.${ext.isEmpty ? 'jpg' : ext}');
          bytes.add(b);
        }
        pics.addAll(await Api.uploadImages(bytes, names));
      }
      await Api.evaluateAdd(widget.activityId, star: _star, content: content, pics: pics);
      if (!mounted) return;
      _toast(widget.isEdit ? '评价已更新' : '评价成功');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = '$e';
        _submitting = false;
      });
    }
  }

  Widget _starRow() {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 1; i <= 5; i++)
        GestureDetector(
            onTap: () => setState(() => _star = i),
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(i <= _star ? Icons.star : Icons.star_border,
                    size: 36, color: Colors.amber.shade800))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _text.text.trim().isNotEmpty && !_submitting;
    return Scaffold(
      appBar: AppBar(
          title: Text((widget.isEdit ? '编辑评价「' : '评价「') +
              (widget.title.isEmpty ? '活动' : widget.title) +
              '」')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.cover.isNotEmpty)
            ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(widget.cover, height: 120, fit: BoxFit.cover,
                    errorBuilder: (c, o, s) => Container(height: 120, color: Colors.grey.shade200))),
          const SizedBox(height: 16),
          Text('总体评价', style: TextStyle(fontSize: 14, color: Colors.grey.shade700)),
          const SizedBox(height: 8),
          _starRow(),
          const SizedBox(height: 16),
          Text('评价内容（必填，最多 100 字）',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700)),
          const SizedBox(height: 8),
          TextField(
              controller: _text,
              maxLength: 100,
              maxLines: 4,
              minLines: 4,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '说说你对这次活动的感受吧…'),
              style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 16),
          Text('上传图片（可选，最多 10 张）',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // 编辑模式：服务端已有图片（可删除，删除后不再回传 id）
            for (var i = 0; i < _existing.length; i++)
              SizedBox(
                  width: 72,
                  height: 72,
                  child: Stack(children: [
                    Positioned.fill(
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                                (this._existing[i]['url'] ?? (this._existing[i]['name'] ?? '').toString())
                                    .toString(),
                                fit: BoxFit.cover,
                                errorBuilder: (c, o, s) => Container(
                                    color: Colors.grey.shade200,
                                    child: const Icon(Icons.image,
                                        size: 20, color: Colors.grey))))),
                    Positioned(
                        top: 2,
                        right: 2,
                        child: GestureDetector(
                            onTap: () => setState(() => _existing.removeAt(i)),
                            child: Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle),
                                child: const Icon(Icons.close,
                                    size: 14, color: Colors.white)))),
                  ])),
            for (var i = 0; i < _pics.length; i++)
              SizedBox(
                  width: 72,
                  height: 72,
                  child: Stack(children: [
                    Positioned.fill(
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(File(_pics[i].path),
                                fit: BoxFit.cover,
                                errorBuilder: (c, o, s) => Container(color: Colors.grey.shade200)))),
                    Positioned(
                        top: 2, right: 2, child: GestureDetector(onTap: () => setState(() => _pics.removeAt(i)), child: Container(
                            width: 20, height: 20,
                            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            child: const Icon(Icons.close, size: 14, color: Colors.white)))),
                  ])),
            if (_pics.length + _existing.length < 10)
              GestureDetector(
                  onTap: _pickImages,
                  child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300)),
                      child: const Icon(Icons.add_photo_alternate_outlined,
                          color: Colors.grey))),
          ]),
          if (_err != null) ...[
            const SizedBox(height: 12),
            Text(_err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
          ],
          const SizedBox(height: 20),
          SizedBox(
              height: 48,
              child: ElevatedButton(
                  onPressed: canSubmit ? _submit : null,
                  child: _submitting
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(widget.isEdit ? '保存修改' : '提交评价',
                          style: const TextStyle(fontSize: 15)))),
        ],
      ),
    );
  }
}


import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'lib_api.dart';
import 'lib_appearance.dart';

/// Publish a post (campus life) with optional images (official: upload pics
/// first, then Statuses/publish with pic = picId1;picId2;...).
class PostNewPage extends StatefulWidget {
  const PostNewPage({super.key});

  @override
  State<PostNewPage> createState() => _PostNewPageState();
}

class _PostNewPageState extends State<PostNewPage> {
  static const _maxPics = 4;
  final _ctrl = TextEditingController();
  final _picker = ImagePicker();
  List<File> _pics = [];
  bool _sending = false;
  bool _picking = false;
  String? _busyText;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final r = await _picker.pickImage(
          source: src, imageQuality: 80, maxWidth: 1600);
      if (r == null || !mounted) return;
      setState(() => _pics = [..._pics, File(r.path)]);
    } catch (_) {
      // cancelled or no permission
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty && _pics.isEmpty) return;
    if (_sending) return;
    setState(() {
      _sending = true;
      _busyText = _pics.isEmpty ? null : '图片上传中...';
    });
    try {
      final pics = <String>[];
      if (_pics.isNotEmpty) {
        final files = <({String name, List<int> bytes})>[];
        for (var i = 0; i < _pics.length; i++) {
          final f = _pics[i];
          files.add((name: (i + 1).toString(), bytes: await f.readAsBytes()));
        }
        pics.addAll(await Api.uploadPics(files
            .map((f) => (name: f.name, bytes: Uint8List.fromList(f.bytes)))
            .toList()));
      }
      final ok = await Api.publishWeibo(text, pics: pics);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('发布失败')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('发布失败: ' + e.toString())));
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _busyText = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('发动态'),
        actions: [
          TextButton(
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text('发布',
                      style:
                          TextStyle(color: kPrimary, fontSize: 14))),
        ],
      ),
      body: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                    controller: _ctrl,
                    maxLines: 8,
                    minLines: 4,
                    autofocus: true,
                    decoration: const InputDecoration(
                        hintText: '分享你的校园生活...',
                        filled: true,
                        contentPadding: EdgeInsets.all(14),
                        border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(12)),
                            borderSide: BorderSide.none))),
                const SizedBox(height: 12),
                Row(children: [
                  _pickBtn(Icons.photo_library_outlined, '图片',
                      () => _pick(ImageSource.gallery)),
                  const SizedBox(width: 10),
                  _pickBtn(Icons.photo_camera_outlined, '拍照',
                      () => _pick(ImageSource.camera)),
                  if (_busyText != null) ...[
                    const SizedBox(width: 14),
                    SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2)),
                    const SizedBox(width: 6),
                    Text(_busyText!,
                        style: const TextStyle(
                            fontSize: 12, color: Colors.grey)),
                  ],
                ]),
                if (_pics.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var i = 0; i < _pics.length; i++)
                      Stack(children: [
                        ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(_pics[i],
                                width: 76, height: 76, fit: BoxFit.cover)),
                        Positioned(
                            right: -6,
                            top: -6,
                            child: InkWell(
                                onTap: () => setState(
                                    () => _pics.removeAt(i)),
                                child: CircleAvatar(
                                    radius: 9,
                                    backgroundColor: Colors.black54,
                                    child: const Icon(Icons.close,
                                        size: 12, color: Colors.white)))),
                      ]),
                  ]),
                ],
              ])),
    );
  }

  Widget _pickBtn(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _sending || _picking ? null : onTap,
        child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
                color: const Color(0xFFF2F5FA),
                borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              Icon(icon, size: 18, color: kPrimary),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 13, color: kPrimary)),
            ])));
  }
}


import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 签到 / 签退完成后的结果提示。
///
/// 扫码签到（学生扫活动码、签到员扫学生码）与定位签到共用：
/// 成功时给出绿色对勾 + 轻震动 + 关键信息（活动 / 时间 / 地点），
/// 失败时红色感叹号 + 服务端原因。返回 true 表示点了主按钮。
///
/// [autoClose] 非空时自动关闭（签到员连续扫码场景，不打断节奏）。
Future<bool> showSignFeedback(
  BuildContext context, {
  required bool ok,
  required String title,
  String subtitle = '',
  List<List<String>> rows = const [],
  String message = '',
  String primaryLabel = '好的',
  String secondaryLabel = '',
  Duration? autoClose,
}) async {
  if (ok) {
    // 无触感反馈的设备会静默忽略
    HapticFeedback.mediumImpact();
  }
  final res = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _SignFeedbackDialog(
      ok: ok,
      title: title,
      subtitle: subtitle,
      rows: rows,
      message: message,
      primaryLabel: primaryLabel,
      secondaryLabel: secondaryLabel,
      autoClose: autoClose,
    ),
  );
  return res ?? false;
}

class _SignFeedbackDialog extends StatefulWidget {
  const _SignFeedbackDialog({
    required this.ok,
    required this.title,
    required this.subtitle,
    required this.rows,
    required this.message,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.autoClose,
  });

  final bool ok;
  final String title;
  final String subtitle;
  final List<List<String>> rows;
  final String message;
  final String primaryLabel;
  final String secondaryLabel;
  final Duration? autoClose;

  @override
  State<_SignFeedbackDialog> createState() => _SignFeedbackDialogState();
}

class _SignFeedbackDialogState extends State<_SignFeedbackDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.autoClose != null) {
      _timer = Timer(widget.autoClose!, () {
        if (mounted) Navigator.of(context).maybePop(false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.ok ? const Color(0xFF12B76A) : const Color(0xFFE5484D);
    final rows = widget.rows.where((r) => r.length >= 2 && r[1].isNotEmpty);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                widget.ok ? Icons.check_rounded : Icons.priority_high_rounded,
                size: 34,
                color: color,
              ),
            ),
            const SizedBox(height: 12),
            Text(widget.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: color)),
            if (widget.subtitle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(widget.subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.black87)),
            ],
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(r[0],
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey)),
                      ),
                      Expanded(
                        child: Text(r[1],
                            style: const TextStyle(fontSize: 12.5)),
                      ),
                    ],
                  ),
                ),
            ],
            if (widget.message.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(widget.message,
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.secondaryLabel.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(widget.secondaryLabel),
          ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: color),
          child: Text(widget.primaryLabel),
        ),
      ],
    );
  }
}

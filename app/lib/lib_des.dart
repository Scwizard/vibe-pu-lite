import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/block/des_base.dart';

/// DES/ECB/PKCS5 replicate of the official app's DesUtil.
/// Key = first 8 bytes of "TG123!@#..." after DESKeySpec parity fix:
/// 54 46 31 32 32 20 40 23  (verified byte-for-byte on Android 9)
const List<int> _k = [0x54, 0x46, 0x31, 0x32, 0x32, 0x20, 0x40, 0x23];

/// Single-block DES via pointycastle's DesBase (same core as DESedeEngine).
String puDesEncrypt(String plain) {
  final input = utf8.encoder.convert(plain);
  final pad = 8 - (input.length % 8);
  final data = Uint8List(input.length + pad);
  data.setRange(0, input.length, input);
  data.fillRange(input.length, data.length, pad);
  final base = DesBase();
  final wk = base.generateWorkingKey(true, Uint8List.fromList(_k));
  final out = BytesBuilder();
  for (var i = 0; i < data.length; i += 8) {
    final block = Uint8List(8);
    base.desFunc(wk, data, i, block, 0);
    out.add(block);
  }
  return base64.encode(out.toBytes());
}

/// DES/ECB/PKCS5 decrypt — the official DesUtil.decrypt (inverse of
/// puDesEncrypt). Returns null when the input is not valid PU QR payload.
String? puDesDecrypt(String b64) {
  Uint8List data;
  try {
    data = base64.decode(b64.trim());
  } catch (_) {
    return null;
  }
  if (data.isEmpty || data.length % 8 != 0) return null;
  final base = DesBase();
  final wk = base.generateWorkingKey(false, Uint8List.fromList(_k));
  final out = BytesBuilder();
  for (var i = 0; i < data.length; i += 8) {
    final block = Uint8List(8);
    base.desFunc(wk, data, i, block, 0);
    out.add(block);
  }
  final bytes = out.toBytes();
  final pad = bytes[bytes.length - 1];
  if (pad < 1 || pad > 8 || pad > bytes.length) return null;
  for (var i = bytes.length - pad; i < bytes.length; i++) {
    if (bytes[i] != pad) return null;
  }
  try {
    return utf8.decode(bytes.sublist(0, bytes.length - pad));
  } catch (_) {
    return null;
  }
}

/// hex helper for tests
String _hex(Uint8List b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

class DesTest {
  /// hex of raw ECB ciphertext (for vector verification)
  static String encHex(String plain) {
    final input = utf8.encoder.convert(plain);
    final pad = 8 - (input.length % 8);
    final data = Uint8List(input.length + pad);
    data.setRange(0, input.length, input);
    data.fillRange(input.length, data.length, pad);
    final base = DesBase();
    final wk = base.generateWorkingKey(true, Uint8List.fromList(_k));
    final out = BytesBuilder();
    for (var i = 0; i < data.length; i += 8) {
      final block = Uint8List(8);
      base.desFunc(wk, data, i, block, 0);
      out.add(block);
    }
    return _hex(out.toBytes());
  }
}

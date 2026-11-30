import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';

  final Uint8List _xsignKey = Uint8List.fromList(
      [0x79, 0x79, 0x00, 0x13, 0x05, 0x31, 0x02, 0x2b, 0x0d, 0x11, 0x0b, 0x09, 0x04, 0x1d, 0x3c, 0x0b]);
  final Random _rng = Random.secure();

  String xsign() {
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

  String _uuid() {
    // 8-4-4-4-12 hex, version/variant bits set like java UUID
    final b = List<int>.generate(16, (_) => _rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int x) => x.toRadixString(16).padLeft(2, '0');
    return '${h(b[0])}${h(b[1])}${h(b[2])}${h(b[3])}-${h(b[4])}${h(b[5])}-${h(b[6])}${h(b[7])}-${h(b[8])}${h(b[9])}-${h(b[10])}${h(b[11])}${h(b[12])}${h(b[13])}${h(b[14])}${h(b[15])}';
  }

  /// LUT headers incl. Authorization + X-Sign (official app adds X-Sign to every LUT call)
void main() {
  print('XSIGN:' + xsign());
}

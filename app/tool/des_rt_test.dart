import '../lib/lib_des.dart';

void main() {
  final plain = 'xyhui://user/310453266481191/1750000000/张测试';
  final enc = puDesEncrypt(plain);
  final dec = puDesDecrypt(enc);
  print('enc: $enc');
  print('dec: $dec');
  print('roundtrip: ' + (dec == plain ? 'PASS' : 'FAIL'));
  // garbage inputs must return null
  print('garbage: ' + (puDesDecrypt('not-base64!!') == null ? 'PASS' : 'FAIL'));
  print('short: ' + (puDesDecrypt('AAAA') == null ? 'PASS' : 'FAIL'));
  print('rand-b64: ' + (puDesDecrypt('aGVsbG8gd29ybGQ=') == null || puDesDecrypt('aGVsbG8gd29ybGQ=')!.isEmpty ? 'ok(null-or-empty)' : 'FAIL'));
}

import 'lib_des.dart';

void main() {
  final v1 = DesTest.encHex('abcdefgh');
  final v2 = DesTest.encHex('xyhui://user/42/170000000/alice');
  print('enc8 : $v1');
  print('expect: c8090ff2abbf348f6ffe52b2e9051943');
  print('MATCH8: ${v1 == 'c8090ff2abbf348f6ffe52b2e9051943'}');
  print('enc31: $v2');
  print('expect: 26bc8f03faffeab2228be9cf9dca60b78a3eb2f052b2e5670abfabddc10e3b61');
  print('MATCH31: ${v2 == '26bc8f03faffeab2228be9cf9dca60b78a3eb2f052b2e5670abfabddc10e3b61'}');
}

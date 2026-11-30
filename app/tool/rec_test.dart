import 'dart:typed_data';

void main() async {
  final files = <({String name, List<int> bytes})>[];
  final b = Uint8List.fromList([1, 2, 3]);
  files.add(({name: '1', bytes: b}));
  final out = files.map((f) => ({name: f.name, bytes: f.bytes})).toList();
  print(out.map((e) => e.name).join(','));
}

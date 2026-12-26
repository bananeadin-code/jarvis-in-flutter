import 'dart:convert';

import 'package:jarvis_brain/src/llm/sse.dart';
import 'package:test/test.dart';

Stream<List<int>> chunks(List<String> parts) {
  return Stream.fromIterable(parts.map(utf8.encode));
}

void main() {
  test('arma eventos aunque lleguen partidos', () async {
    final events = await parseSse(
      chunks([
        'event: a\ndata: {"x":',
        '1}\n\n: ping\n\nevent: b\ndata: uno\n',
        'data: dos\n\n',
      ]),
    ).toList();

    expect(events.map((e) => e.event), ['a', 'b']);
    expect(events.first.data, '{"x":1}');
    expect(events.last.data, 'uno\ndos');
  });

  test('decodifica caracteres de varios bytes partidos', () async {
    final bytes = utf8.encode('data: Señor\n\n');
    final events = await parseSse(
      Stream.fromIterable([bytes.sublist(0, 9), bytes.sublist(9)]),
    ).toList();

    expect(events.single.data, 'Señor');
  });
}

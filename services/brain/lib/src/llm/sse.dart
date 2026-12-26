import 'dart:convert';

class SseEvent {
  const SseEvent(this.event, this.data);

  final String event;
  final String data;
}

Stream<SseEvent> parseSse(Stream<List<int>> bytes) async* {
  var event = 'message';
  final data = StringBuffer();

  final lines = bytes.transform(utf8.decoder).transform(const LineSplitter());

  await for (final line in lines) {
    if (line.isEmpty) {
      if (data.isNotEmpty) {
        yield SseEvent(event, data.toString());
      }
      event = 'message';
      data.clear();
      continue;
    }
    if (line.startsWith(':')) {
      continue;
    }
    final colon = line.indexOf(':');
    final field = colon == -1 ? line : line.substring(0, colon);
    var value = colon == -1 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) {
      value = value.substring(1);
    }
    switch (field) {
      case 'event':
        event = value;
      case 'data':
        if (data.isNotEmpty) {
          data.write('\n');
        }
        data.write(value);
    }
  }

  if (data.isNotEmpty) {
    yield SseEvent(event, data.toString());
  }
}

class SentenceBuffer {
  static final _boundary = RegExp(r'[.!?…;:]+\s+|\n+');

  var _pending = '';

  List<String> add(String text) {
    _pending += text;
    final sentences = <String>[];
    var consumed = 0;
    for (final match in _boundary.allMatches(_pending)) {
      final sentence = _pending.substring(consumed, match.end).trim();
      if (sentence.isNotEmpty) {
        sentences.add(sentence);
      }
      consumed = match.end;
    }
    _pending = _pending.substring(consumed);
    return sentences;
  }

  List<String> flush() {
    final rest = _pending.trim();
    _pending = '';
    return rest.isEmpty ? const [] : [rest];
  }

  void reset() => _pending = '';
}

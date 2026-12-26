import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/core/credentials.dart';

void main() {
  test('normaliza la dirección del Brain', () {
    expect(
      normalizeBrainUrl(' pc.ejemplo.ts.net/ ').toString(),
      'https://pc.ejemplo.ts.net',
    );
    expect(
      normalizeBrainUrl('https://pc.ejemplo.ts.net:8443/algo').toString(),
      'https://pc.ejemplo.ts.net:8443',
    );
  });

  test('rechaza direcciones vacías o sin https', () {
    expect(() => normalizeBrainUrl(''), throwsFormatException);
    expect(
      () => normalizeBrainUrl('http://100.64.0.1:8080'),
      throwsFormatException,
    );
  });

  test('deriva la dirección del WebSocket y los headers', () {
    final credentials = Credentials(
      brainUrl: Uri.parse('https://pc.ejemplo.ts.net'),
      token: 'jdv_x',
      deviceName: 'Galaxy A53',
    );

    expect(credentials.socketUrl.toString(), 'wss://pc.ejemplo.ts.net/ws');
    expect(credentials.authHeaders, {'authorization': 'Bearer jdv_x'});
  });
}

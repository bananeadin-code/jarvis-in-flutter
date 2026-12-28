import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_in_flutter/features/tools/comms_api.g.dart';
import 'package:jarvis_in_flutter/features/tools/comms_tools.dart';

final now = DateTime(2026, 12, 28, 12);

ContactPhone phone(
  String name,
  String number, {
  bool mobile = true,
  String label = 'Móvil',
}) => ContactPhone(name: name, number: number, mobile: mobile, label: label);

class FakeCommsApi extends Fake implements CommsHostApi {
  var granted = true;
  var whatsAppService = true;
  var whatsAppResult = WhatsAppResult.sent;
  DeviceLocation? here;
  final calls = <String>[];
  var book = [
    phone('Ana Torres', '+525511112222'),
    phone('Ana María López', '+525533334444'),
    phone('Mamá', '+525555556666'),
    phone('Luis Pérez', '+525577778888'),
    phone('Luis Pérez', '+525599990000', mobile: false, label: 'Trabajo'),
    phone('Óscar', '+525512121212'),
    phone('Óscar', '+525534343434'),
  ];

  @override
  Future<CommsPermissions> permissions() async => CommsPermissions(
    contacts: granted,
    calls: granted,
    answerCalls: granted,
    sms: granted,
    location: granted,
    whatsAppService: whatsAppService,
  );

  @override
  Future<List<ContactPhone>> contacts() async => book;

  @override
  Future<WhatsAppResult> sendWhatsApp(
    String number,
    String text,
    String contactName,
  ) async {
    calls.add('whatsapp $number $contactName $text');
    return whatsAppResult;
  }

  @override
  Future<void> sendSms(String number, String text) async =>
      calls.add('sms $number $text');

  @override
  Future<bool> call(String number) async {
    calls.add('call $number');
    return true;
  }

  @override
  Future<bool> answerCall() async {
    calls.add('answer');
    return true;
  }

  @override
  Future<bool> endCall() async {
    calls.add('end');
    return true;
  }

  @override
  Future<DeviceLocation?> location() async => here;
}

void main() {
  late FakeCommsApi api;
  late CommsTools tools;

  setUp(() {
    api = FakeCommsApi();
    tools = CommsTools(api, clock: () => now);
  });

  test('busca contactos sin acentos y por nombre parcial', () async {
    final mama = await tools.findContacts({'nombre': 'mama'});
    expect(mama['contactos'], [
      {
        'nombre': 'Mamá',
        'numeros': [
          {'numero': '+525555556666', 'tipo': 'Móvil'},
        ],
      },
    ]);
    expect((await tools.findContacts({'nombre': 'Ana'}))['total'], 2);
    expect((await tools.findContacts({'nombre': 'ana tor'}))['total'], 1);
    expect((await tools.findContacts({'nombre': 'Pedro'}))['total'], 0);
  });

  test('WhatsApp se envía al número del contacto encontrado', () async {
    expect(
      await tools.sendWhatsApp({
        'contacto': 'ana torres',
        'texto': 'Llego en 10',
      }),
      {'enviado': true, 'app': 'WhatsApp', 'para': 'Ana Torres'},
    );
    expect(api.calls, ['whatsapp +525511112222 Ana Torres Llego en 10']);
  });

  test('si hay varios contactos pregunta y no envía nada', () async {
    final result = await tools.sendWhatsApp({
      'contacto': 'Ana',
      'texto': 'Hola',
    });

    expect(result['enviado'], isFalse);
    expect(result['opciones'], ['Ana Torres', 'Ana María López']);
    expect(api.calls, isEmpty);
  });

  test('con varios números usa el único móvil o pregunta', () async {
    await tools.call({'contacto': 'Luis'});
    expect(api.calls, ['call +525577778888']);

    final both = await tools.call({'contacto': 'Óscar'});
    expect(both['llamando'], isFalse);
    expect(both['numeros'], hasLength(2));

    await tools.call({'contacto': 'oscar', 'numero': '34343434'});
    expect(api.calls.last, 'call +525534343434');
  });

  test('nunca usa un número que no sea del contacto', () async {
    final result = await tools.sendSms({
      'contacto': 'Mamá',
      'numero': '5500000000',
      'texto': 'Hola',
    });

    expect(result['enviado'], isFalse);
    expect(result['mensaje'], contains('no es de Mamá'));
    expect(api.calls, isEmpty);
  });

  test('los fallos de WhatsApp se explican sin decir que se envió', () async {
    api.whatsAppResult = WhatsAppResult.wrongChat;
    final wrong = await tools.sendWhatsApp({
      'contacto': 'Mamá',
      'texto': 'Hola',
    });
    api.whatsAppResult = WhatsAppResult.timeout;
    final slow = await tools.sendWhatsApp({
      'contacto': 'Mamá',
      'texto': 'Hola',
    });

    expect(wrong['enviado'], isFalse);
    expect(wrong['mensaje'], contains('chat distinto'));
    expect(slow['enviado'], isFalse);
    expect(slow['mensaje'], contains('sin enviar'));
  });

  test('sin el servicio de WhatsApp explica cómo activarlo', () async {
    api.whatsAppService = false;

    final result = await tools.sendWhatsApp({
      'contacto': 'Mamá',
      'texto': 'Hola',
    });

    expect(result['enviado'], isFalse);
    expect(result['mensaje'], contains('Envío por WhatsApp'));
    expect(api.calls, isEmpty);
  });

  test('sin permisos explica dónde darlos y no toca nada', () async {
    api.granted = false;

    expect(
      (await tools.findContacts({'nombre': 'Ana'}))['mensaje'],
      contains('Permisos de llamadas y contactos'),
    );
    expect((await tools.call({'contacto': 'Mamá'}))['llamando'], isFalse);
    expect((await tools.endCall({}))['colgada'], isFalse);
    expect((await tools.location({}))['ok'], isFalse);
    expect(api.calls, isEmpty);
  });

  test('la confirmación muestra el nombre y el número reales', () async {
    expect(
      await tools.describe('whatsapp_send', {
        'contacto': 'mama',
        'texto': 'Ya voy',
      }),
      'Enviar por WhatsApp a Mamá (+525555556666): «Ya voy»',
    );
    expect(
      await tools.describe('call_start', {'contacto': 'Luis'}),
      'Llamar a Luis Pérez (+525577778888)',
    );
    expect(await tools.describe('sms_send', {'contacto': 'Ana'}), isNull);
  });

  test('contestar y colgar', () async {
    expect(await tools.answerCall({}), {'ok': true});
    expect(await tools.endCall({}), {'colgada': true});
    expect(api.calls, ['answer', 'end']);
  });

  test('la ubicación trae un enlace de mapas', () async {
    api.here = DeviceLocation(
      latitude: 19.4326077,
      longitude: -99.133208,
      accuracy: 12.4,
      time: now.subtract(const Duration(minutes: 2)).millisecondsSinceEpoch,
    );

    expect(await tools.location({}), {
      'ok': true,
      'latitud': 19.4326077,
      'longitud': -99.133208,
      'precisionMetros': 12,
      'haceMinutos': 2,
      'enlace': 'https://maps.google.com/?q=19.432608,-99.133208',
    });

    api.here = null;
    expect((await tools.location({}))['ok'], isFalse);
  });

  test('rechaza textos vacíos o demasiado largos', () async {
    await expectLater(
      tools.sendSms({'contacto': 'Mamá', 'texto': '  '}),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      tools.sendWhatsApp({'contacto': 'Mamá', 'texto': 'a' * 1001}),
      throwsA(isA<FormatException>()),
    );
  });
}

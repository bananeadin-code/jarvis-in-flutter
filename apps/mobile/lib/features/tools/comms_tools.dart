import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comms_api.g.dart';
import 'phone_tools.dart';

class CommsTools {
  CommsTools(this._api, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const maxText = 1000;
  static const maxOptions = 8;
  static const _settingsHint =
      'El usuario puede darlo desde el menú de Jarvis, en Permisos de '
      'llamadas y contactos.';
  static const _whatsAppHint =
      'El envío por WhatsApp no está activado. El usuario debe abrir el menú '
      'de Jarvis, entrar en Envío por WhatsApp y encender Jarvis en '
      'Accesibilidad.';

  final CommsHostApi _api;
  final DateTime Function() _clock;

  Future<Map<String, Object?>> findContacts(Map<String, Object?> input) async {
    final name = _requiredText(input, 'nombre', 100);
    if (!(await _api.permissions()).contacts) {
      return _noPermission('leer tus contactos');
    }
    final matches = _match(await _api.contacts(), name);
    return {
      'total': matches.length,
      'contactos': [
        for (final contact in matches.take(maxOptions))
          {
            'nombre': contact.name,
            'numeros': [
              for (final phone in contact.phones)
                {'numero': phone.number, 'tipo': phone.label},
            ],
          },
      ],
    };
  }

  Future<Map<String, Object?>> sendWhatsApp(Map<String, Object?> input) async {
    final text = _requiredText(input, 'texto', maxText);
    final permissions = await _api.permissions();
    if (!permissions.contacts) {
      return {..._noPermission('leer tus contactos'), 'enviado': false};
    }
    if (!permissions.whatsAppService) {
      return {'enviado': false, 'mensaje': _whatsAppHint};
    }
    final target = await _resolve(input);
    if (target is! _Target) {
      return {...target as Map<String, Object?>, 'enviado': false};
    }
    final result = await _api.sendWhatsApp(target.number, text, target.name);
    return switch (result) {
      WhatsAppResult.sent => {
        'enviado': true,
        'app': 'WhatsApp',
        'para': target.name,
      },
      WhatsAppResult.notInstalled => {
        'enviado': false,
        'mensaje': 'WhatsApp no está instalado.',
      },
      WhatsAppResult.noService => {'enviado': false, 'mensaje': _whatsAppHint},
      WhatsAppResult.wrongChat => {
        'enviado': false,
        'mensaje':
            'WhatsApp abrió un chat distinto al de ${target.name}, así que '
            'no se envió nada.',
      },
      WhatsAppResult.timeout => {
        'enviado': false,
        'mensaje':
            'No se pudo confirmar el envío. Puede que ese número no tenga '
            'WhatsApp, que el teléfono esté bloqueado o que Jarvis no esté en '
            'pantalla. El mensaje pudo quedar escrito en el chat sin enviar.',
      },
    };
  }

  Future<Map<String, Object?>> sendSms(Map<String, Object?> input) async {
    final text = _requiredText(input, 'texto', maxText);
    final permissions = await _api.permissions();
    if (!permissions.contacts || !permissions.sms) {
      return {..._noPermission('enviar SMS'), 'enviado': false};
    }
    final target = await _resolve(input);
    if (target is! _Target) {
      return {...target as Map<String, Object?>, 'enviado': false};
    }
    await _api.sendSms(target.number, text);
    return {'enviado': true, 'app': 'SMS', 'para': target.name};
  }

  Future<Map<String, Object?>> call(Map<String, Object?> input) async {
    final permissions = await _api.permissions();
    if (!permissions.contacts || !permissions.calls) {
      return {..._noPermission('hacer llamadas'), 'llamando': false};
    }
    final target = await _resolve(input);
    if (target is! _Target) {
      return {...target as Map<String, Object?>, 'llamando': false};
    }
    final started = await _api.call(target.number);
    return {'llamando': started, 'a': target.name};
  }

  Future<Map<String, Object?>> answerCall(Map<String, Object?> input) async {
    if (!(await _api.permissions()).answerCalls) {
      return {..._noPermission('contestar llamadas'), 'ok': false};
    }
    return {'ok': await _api.answerCall()};
  }

  Future<Map<String, Object?>> endCall(Map<String, Object?> input) async {
    if (!(await _api.permissions()).answerCalls) {
      return {..._noPermission('colgar llamadas'), 'colgada': false};
    }
    return {'colgada': await _api.endCall()};
  }

  Future<Map<String, Object?>> location(Map<String, Object?> input) async {
    if (!(await _api.permissions()).location) {
      return {..._noPermission('ver tu ubicación'), 'ok': false};
    }
    final here = await _api.location();
    if (here == null) {
      return {
        'ok': false,
        'mensaje': 'La ubicación está apagada o no hay señal para obtenerla.',
      };
    }
    final latitude = here.latitude.toStringAsFixed(6);
    final longitude = here.longitude.toStringAsFixed(6);
    return {
      'ok': true,
      'latitud': here.latitude,
      'longitud': here.longitude,
      'precisionMetros': here.accuracy.round(),
      'haceMinutos': _clock()
          .difference(DateTime.fromMillisecondsSinceEpoch(here.time))
          .inMinutes,
      'enlace': 'https://maps.google.com/?q=$latitude,$longitude',
    };
  }

  Future<String?> describe(String tool, Map<String, Object?> input) async {
    final permissions = await _api.permissions();
    if (!permissions.contacts) {
      return null;
    }
    final Object target;
    try {
      target = await _resolve(input);
    } on FormatException {
      return null;
    }
    if (target is! _Target) {
      return null;
    }
    final who = '${target.name} (${target.number})';
    final text = input['texto'];
    return switch (tool) {
      'whatsapp_send' when text is String =>
        'Enviar por WhatsApp a $who: «$text»',
      'sms_send' when text is String => 'Enviar un SMS a $who: «$text»',
      'call_start' => 'Llamar a $who',
      _ => null,
    };
  }

  Future<Object> _resolve(Map<String, Object?> input) async {
    final name = _requiredText(input, 'contacto', 100);
    final wanted = input['numero'];
    if (wanted != null && wanted is! String) {
      throw FormatException('Número no válido: $wanted');
    }
    final matches = _match(await _api.contacts(), name);
    if (matches.isEmpty) {
      return {'mensaje': 'No hay ningún contacto que se llame «$name».'};
    }
    if (matches.length > 1) {
      return {
        'mensaje': 'Hay varios contactos con ese nombre; pregunta cuál.',
        'opciones': [
          for (final contact in matches.take(maxOptions)) contact.name,
        ],
      };
    }
    final contact = matches.single;
    final phones = contact.phones;
    if (wanted is String) {
      final chosen = phones.where((phone) => _sameNumber(phone.number, wanted));
      if (chosen.isEmpty) {
        return {
          'mensaje': 'Ese número no es de ${contact.name}.',
          'numeros': _numbers(phones),
        };
      }
      return _Target(contact.name, chosen.first.number);
    }
    if (phones.length == 1) {
      return _Target(contact.name, phones.single.number);
    }
    final mobiles = phones.where((phone) => phone.mobile).toList();
    if (mobiles.length == 1) {
      return _Target(contact.name, mobiles.single.number);
    }
    return {
      'mensaje': '${contact.name} tiene varios números; pregunta cuál.',
      'numeros': _numbers(phones),
    };
  }

  static List<_Contact> _match(List<ContactPhone> phones, String query) {
    final byName = <String, List<ContactPhone>>{};
    for (final phone in phones) {
      byName.putIfAbsent(phone.name, () => []).add(phone);
    }
    final words = PhoneTools.normalize(query).split(' ');
    bool every(String name, bool Function(String word, String part) test) {
      final parts = PhoneTools.normalize(name).split(' ');
      return words.every((word) => parts.any((part) => test(word, part)));
    }

    for (final test in <bool Function(String)>[
      (name) => PhoneTools.normalize(name) == words.join(' '),
      (name) => every(name, (word, part) => part == word),
      (name) => every(name, (word, part) => part.startsWith(word)),
    ]) {
      final found = [
        for (final MapEntry(:key, :value) in byName.entries)
          if (test(key)) _Contact(key, value),
      ];
      if (found.isNotEmpty) {
        return found;
      }
    }
    return const [];
  }

  static bool _sameNumber(String a, String b) {
    final x = a.replaceAll(RegExp(r'\D'), '');
    final y = b.replaceAll(RegExp(r'\D'), '');
    if (x.length < 7 || y.length < 7) {
      return x == y;
    }
    return x.endsWith(y) || y.endsWith(x);
  }

  static List<Map<String, Object?>> _numbers(List<ContactPhone> phones) => [
    for (final phone in phones) {'numero': phone.number, 'tipo': phone.label},
  ];

  static String _requiredText(
    Map<String, Object?> input,
    String key,
    int maxLength,
  ) {
    final value = input[key];
    if (value is! String || value.trim().isEmpty || value.length > maxLength) {
      throw FormatException('Valor de $key no válido: $value');
    }
    return value.trim();
  }

  static Map<String, Object?> _noPermission(String what) => {
    'permiso': false,
    'mensaje': 'Jarvis no tiene permiso para $what. $_settingsHint',
  };
}

class _Contact {
  const _Contact(this.name, this.phones);

  final String name;
  final List<ContactPhone> phones;
}

class _Target {
  const _Target(this.name, this.number);

  final String name;
  final String number;
}

final commsApiProvider = Provider<CommsHostApi>((ref) => CommsHostApi());

final commsToolsProvider = Provider<CommsTools>(
  (ref) => CommsTools(ref.watch(commsApiProvider)),
);

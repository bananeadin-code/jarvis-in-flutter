import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:local_auth/local_auth.dart';

import '../tools/comms_tools.dart';
import '../tools/notification_tools.dart';

class PendingConfirmation {
  const PendingConfirmation({
    required this.confirmId,
    required this.replyTo,
    required this.level,
    required this.text,
    this.attempt = 0,
  });

  final String confirmId;
  final String replyTo;
  final ApprovalLevel level;
  final String text;
  final int attempt;

  bool get needsBiometric => level == ApprovalLevel.strong;
  String get key => '$confirmId#$attempt';

  PendingConfirmation retry() => PendingConfirmation(
    confirmId: confirmId,
    replyTo: replyTo,
    level: level,
    text: text,
    attempt: attempt + 1,
  );
}

abstract interface class Authenticator {
  Future<bool> authenticate(String reason);
}

class DeviceAuthenticator implements Authenticator {
  DeviceAuthenticator([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
    } on Exception {
      return false;
    }
  }
}

final authenticatorProvider = Provider<Authenticator>(
  (ref) => DeviceAuthenticator(),
);

typedef ConfirmationDescriber = Future<String> Function(ConfirmRequest request);

final confirmationDescriberProvider = Provider<ConfirmationDescriber>((ref) {
  final notifications = ref.watch(notificationToolsProvider);
  final comms = ref.watch(commsToolsProvider);
  return (request) async {
    try {
      final described = switch (request.name) {
        'notifications_reply' => await notifications.describeReply(
          request.input,
        ),
        'whatsapp_send' ||
        'sms_send' ||
        'call_start' => await comms.describe(request.name, request.input),
        _ => null,
      };
      return described ?? request.summary;
    } on Object {
      return request.summary;
    }
  };
});

const _phrases = {
  'claro que si': 'claro',
  'de acuerdo': 'acuerdo',
  'por favor': '',
};

const _fillers = {
  'porfa',
  'porfavor',
  'gracias',
  'jarvis',
  'yarvis',
  'yarbis',
  'oye',
  'pues',
  'entonces',
  'ya',
};

const _yesWords = {
  'si',
  'confirmo',
  'confirmar',
  'confirmado',
  'adelante',
  'dale',
  'claro',
  'ok',
  'okay',
  'vale',
  'acuerdo',
  'correcto',
  'afirmativo',
  'perfecto',
  'hazlo',
  'envialo',
  'enviala',
  'mandalo',
  'mandala',
  'respondele',
  'enviale',
  'mandale',
  'llamale',
  'llamalo',
  'llamala',
  'marcale',
};

const _refusals = {
  'no',
  'nel',
  'cancela',
  'cancelar',
  'cancelalo',
  'detente',
  'alto',
  'espera',
};

const _refusalCompanions = {
  'mejor',
  'lo',
  'envies',
  'mandes',
  'hagas',
  'respondas',
};

bool? parseAnswer(String text) {
  const accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u'};
  var normalized = text
      .toLowerCase()
      .split('')
      .map((char) => accents[char] ?? char)
      .join()
      .replaceAll(RegExp('[^a-zñ ]'), ' ')
      .replaceAll(RegExp(' +'), ' ')
      .trim();
  for (final MapEntry(:key, :value) in _phrases.entries) {
    normalized = normalized.replaceAll(key, value);
  }
  final words = [
    for (final word in normalized.split(' '))
      if (word.isNotEmpty && !_fillers.contains(word)) word,
  ];
  if (words.isEmpty) {
    return null;
  }
  if (words.every(_yesWords.contains)) {
    return true;
  }
  if (words.any(_refusals.contains) &&
      words.every(
        (word) => _refusals.contains(word) || _refusalCompanions.contains(word),
      )) {
    return false;
  }
  return null;
}

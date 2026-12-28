import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:local_auth/local_auth.dart';

import '../tools/notification_tools.dart';

class PendingConfirmation {
  const PendingConfirmation({
    required this.confirmId,
    required this.replyTo,
    required this.level,
    required this.text,
  });

  final String confirmId;
  final String replyTo;
  final ApprovalLevel level;
  final String text;

  bool get needsBiometric => level == ApprovalLevel.strong;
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
  return (request) async {
    if (request.name == 'notifications_reply') {
      return await notifications.describeReply(request.input) ??
          request.summary;
    }
    return request.summary;
  };
});

const _yes = {
  'si',
  'si confirmo',
  'confirmo',
  'confirmar',
  'si envialo',
  'envialo',
  'si hazlo',
  'hazlo',
  'adelante',
  'dale',
  'claro',
  'claro que si',
};

const _no = {
  'no',
  'no gracias',
  'mejor no',
  'cancela',
  'cancelar',
  'no lo envies',
  'no lo hagas',
  'detente',
};

bool? parseAnswer(String text) {
  const accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u'};
  final normalized = text
      .toLowerCase()
      .split('')
      .map((char) => accents[char] ?? char)
      .join()
      .replaceAll(RegExp('[^a-zñ ]'), ' ')
      .replaceAll(RegExp(' +'), ' ')
      .trim();
  if (_yes.contains(normalized)) {
    return true;
  }
  if (_no.contains(normalized)) {
    return false;
  }
  return null;
}

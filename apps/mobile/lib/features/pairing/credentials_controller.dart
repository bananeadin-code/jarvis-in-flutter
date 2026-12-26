import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/credentials.dart';
import 'pairing_api.dart';

class CredentialsController extends AsyncNotifier<Credentials?> {
  @override
  Future<Credentials?> build() {
    return ref.read(credentialsStoreProvider).load();
  }

  Future<void> pair({
    required String brainUrl,
    required String code,
    required String deviceName,
  }) async {
    final Uri url;
    try {
      url = normalizeBrainUrl(brainUrl);
    } on FormatException catch (error) {
      throw PairingException(error.message);
    }
    final credentials = await ref
        .read(pairingApiProvider)
        .pair(brainUrl: url, code: code.trim(), deviceName: deviceName.trim());
    await ref.read(credentialsStoreProvider).save(credentials);
    state = AsyncData(credentials);
  }

  Future<void> forget() async {
    await ref.read(credentialsStoreProvider).clear();
    state = const AsyncData(null);
  }
}

final credentialsProvider =
    AsyncNotifierProvider<CredentialsController, Credentials?>(
      CredentialsController.new,
    );

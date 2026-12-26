import 'dart:convert';
import 'dart:io';

import 'secrets.dart';

class Device {
  const Device({
    required this.id,
    required this.name,
    required this.tokenHash,
    required this.createdAt,
  });

  factory Device.fromJson(Map<String, Object?> json) {
    return Device(
      id: json['id'] as String,
      name: json['name'] as String,
      tokenHash: json['tokenHash'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  final String id;
  final String name;
  final String tokenHash;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'tokenHash': tokenHash,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  Map<String, Object?> toPublicJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

class PairingResult {
  const PairingResult(this.device, this.token);

  final Device device;
  final String token;
}

class _PendingCode {
  _PendingCode(this.code, this.expiresAt);

  final String code;
  final DateTime expiresAt;
  int attempts = 0;
}

class DeviceRegistry {
  DeviceRegistry(
    this._file, {
    DateTime Function()? clock,
    this.codeTtl = const Duration(minutes: 5),
    this.maxAttempts = 5,
  }) : _clock = clock ?? DateTime.now {
    if (_file.existsSync()) {
      final json = jsonDecode(_file.readAsStringSync());
      if (json is List<Object?>) {
        for (final entry in json.whereType<Map<String, Object?>>()) {
          final device = Device.fromJson(entry);
          _devices[device.tokenHash] = device;
        }
      }
    }
  }

  static const tokenPrefix = 'jdv_';

  final File _file;
  final DateTime Function() _clock;
  final Duration codeTtl;
  final int maxAttempts;
  final _devices = <String, Device>{};
  _PendingCode? _pending;

  List<Device> get devices =>
      _devices.values.toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  String createPairingCode() {
    final code = generatePairingCode();
    _pending = _PendingCode(code, _clock().add(codeTtl));
    return formatPairingCode(code);
  }

  PairingResult? pair(String code, String deviceName) {
    final pending = _pending;
    if (pending == null || _clock().isAfter(pending.expiresAt)) {
      _pending = null;
      return null;
    }
    if (!constantTimeEquals(normalizePairingCode(code), pending.code)) {
      pending.attempts++;
      if (pending.attempts >= maxAttempts) {
        _pending = null;
      }
      return null;
    }
    _pending = null;

    final token = generateToken(tokenPrefix);
    final device = Device(
      id: generateId(),
      name: deviceName,
      tokenHash: hashSecret(token),
      createdAt: _clock().toUtc(),
    );
    _devices[device.tokenHash] = device;
    _save();
    return PairingResult(device, token);
  }

  Device? authenticate(String token) {
    if (!token.startsWith(tokenPrefix)) {
      return null;
    }
    return _devices[hashSecret(token)];
  }

  bool revoke(String id) {
    final before = _devices.length;
    _devices.removeWhere((_, device) => device.id == id);
    if (_devices.length == before) {
      return false;
    }
    _save();
    return true;
  }

  void _save() {
    _file.parent.createSync(recursive: true);
    final temporary = File('${_file.path}.tmp');
    temporary.writeAsStringSync(
      const JsonEncoder.withIndent('  ')
          .convert([for (final device in devices) device.toJson()]),
      flush: true,
    );
    temporary.renameSync(_file.path);
  }
}

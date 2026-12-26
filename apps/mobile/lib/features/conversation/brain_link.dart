import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:jarvis_protocol/jarvis_protocol.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/credentials.dart';

sealed class LinkEvent {
  const LinkEvent();
}

final class LinkConnecting extends LinkEvent {
  const LinkConnecting();
}

final class LinkReady extends LinkEvent {
  const LinkReady(this.session);

  final SessionReady session;
}

final class LinkMessage extends LinkEvent {
  const LinkMessage(this.message);

  final ServerMessage message;
}

final class LinkDown extends LinkEvent {
  const LinkDown(this.retryIn);

  final Duration retryIn;
}

final class LinkUnauthorized extends LinkEvent {
  const LinkUnauthorized();
}

abstract interface class BrainLink {
  Stream<LinkEvent> get events;

  void start();

  void send(ClientMessage message);

  Future<void> close();
}

typedef SocketConnector = WebSocketChannel Function(
  Uri uri,
  Map<String, String> headers,
);

WebSocketChannel _connectSocket(Uri uri, Map<String, String> headers) {
  return IOWebSocketChannel.connect(
    uri,
    headers: headers,
    pingInterval: const Duration(seconds: 20),
    connectTimeout: const Duration(seconds: 10),
  );
}

class WebSocketBrainLink implements BrainLink {
  WebSocketBrainLink(
    this.credentials, {
    http.Client? client,
    this._connect = _connectSocket,
    this.baseDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final Credentials credentials;
  final Duration baseDelay;
  final Duration maxDelay;
  final http.Client _client;
  final SocketConnector _connect;
  final _events = StreamController<LinkEvent>.broadcast();
  WebSocketChannel? _channel;
  Timer? _retry;
  var _attempt = 0;
  var _closed = false;

  @override
  Stream<LinkEvent> get events => _events.stream;

  @override
  void start() {
    unawaited(_open());
  }

  @override
  void send(ClientMessage message) {
    _channel?.sink.add(message.encode());
  }

  @override
  Future<void> close() async {
    _closed = true;
    _retry?.cancel();
    await _channel?.sink.close();
    _channel = null;
    _client.close();
    await _events.close();
  }

  Future<void> _open() async {
    if (_closed) {
      return;
    }
    _emit(const LinkConnecting());
    try {
      final me = await _client
          .get(
            credentials.brainUrl.resolve('/me'),
            headers: credentials.authHeaders,
          )
          .timeout(const Duration(seconds: 10));
      if (me.statusCode == 401) {
        _emit(const LinkUnauthorized());
        return;
      }
      if (me.statusCode != 200) {
        _scheduleRetry();
        return;
      }

      final channel = _connect(credentials.socketUrl, credentials.authHeaders);
      await channel.ready;
      if (_closed) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      channel.stream.listen(
        _onFrame,
        onDone: _onDisconnected,
        onError: (Object _) {},
      );
    } on Exception {
      _scheduleRetry();
    }
  }

  void _onFrame(Object? frame) {
    if (frame is! String) {
      return;
    }
    final ServerMessage message;
    try {
      message = ServerMessage.decode(frame);
    } on ProtocolException {
      return;
    }
    if (message is SessionReady) {
      _attempt = 0;
      _emit(LinkReady(message));
    } else {
      _emit(LinkMessage(message));
    }
  }

  void _onDisconnected() {
    _channel = null;
    if (!_closed) {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_closed) {
      return;
    }
    final factor = pow(2, min(_attempt, 5)).toInt();
    final delay = baseDelay * factor > maxDelay ? maxDelay : baseDelay * factor;
    _attempt++;
    _emit(LinkDown(delay));
    _retry = Timer(delay, () => unawaited(_open()));
  }

  void _emit(LinkEvent event) {
    if (!_events.isClosed) {
      _events.add(event);
    }
  }
}

final brainLinkFactoryProvider = Provider<BrainLink Function(Credentials)>(
  (ref) => WebSocketBrainLink.new,
);

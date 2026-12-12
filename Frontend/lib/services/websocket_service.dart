import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/computer.dart';
import '../models/computer_stats.dart';

enum ComputerConnectionStatus {
  disconnected,
  connecting,
  online,
  offline,
}

class WebSocketService extends ChangeNotifier {
  WebSocketService(this.computer);

  final Computer computer;

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _initialTimeout;

  ComputerConnectionStatus _status = ComputerConnectionStatus.disconnected;
  ComputerStats? _stats;
  DateTime? _lastUpdate;
  bool _disposed = false;

  ComputerConnectionStatus get status => _status;
  ComputerStats? get stats => _stats;
  DateTime? get lastUpdate => _lastUpdate;
  bool get isOnline => _status == ComputerConnectionStatus.online;

  Future<void> connect() async {
    await _closeChannel();
    if (_disposed) return;

    _stats = null;
    _lastUpdate = null;

    if (!computer.monitoringEnabled) {
      _setStatus(ComputerConnectionStatus.offline);
      return;
    }

    _setStatus(ComputerConnectionStatus.connecting);

    try {
      final channel = WebSocketChannel.connect(
        Uri.parse('ws://${computer.ip}:${computer.port}/ws'),
      );
      _channel = channel;

      _initialTimeout = Timer(const Duration(seconds: 5), () {
        if (!_disposed && !isOnline) {
          _setStatus(ComputerConnectionStatus.offline);
        }
      });

      _subscription = channel.stream.listen(
        _onMessage,
        onError: (_, _) => _setStatus(ComputerConnectionStatus.offline),
        onDone: () => _setStatus(ComputerConnectionStatus.offline),
        cancelOnError: false,
      );
    } catch (_) {
      _setStatus(ComputerConnectionStatus.offline);
    }
  }

  Future<void> retry() => connect();

  void _onMessage(dynamic message) {
    if (_disposed) return;

    try {
      final decoded = jsonDecode(message.toString());
      if (decoded is! Map) {
        throw const FormatException('JSON inválido');
      }

      final stats = ComputerStats.fromJson(
        Map<String, dynamic>.from(decoded),
      );

      _stats = stats;
      _lastUpdate = DateTime.now();
      _initialTimeout?.cancel();
      _initialTimeout = null;

      if (_status != ComputerConnectionStatus.online) {
        _status = ComputerConnectionStatus.online;
      }

      // Importante: uma mensagem nova não altera o status.
      // Mesmo assim a UI precisa ser reconstruída em tempo real.
      notifyListeners();
    } catch (_) {
      _setStatus(ComputerConnectionStatus.offline);
    }
  }

  void _setStatus(ComputerConnectionStatus value) {
    if (_disposed || _status == value) return;
    _status = value;
    notifyListeners();
  }

  Future<void> _closeChannel() async {
    _initialTimeout?.cancel();
    _initialTimeout = null;

    await _subscription?.cancel();
    _subscription = null;

    await _channel?.sink.close();
    _channel = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _initialTimeout?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}

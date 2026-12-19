import 'dart:async';
import 'dart:io';
import 'dart:convert';

class TelemetryData {
  final int    battMv;
  final String mode;
  final int    throttle;
  final int    steering;
  final bool   espConnected;
  final bool   battLow;
  final int    latencyMs;

  const TelemetryData({
    this.battMv       = 11400,
    this.mode         = 'IDLE',
    this.throttle     = 0,
    this.steering     = 0,
    this.espConnected = false,
    this.battLow      = false,
    this.latencyMs    = 0,
  });

  double get battPct =>
      ((battMv - 9000) / (12600 - 9000) * 100).clamp(0, 100);
  double get battVolts => battMv / 1000.0;
}

class UdpService {
  final String espIp;
  final int    espPort;

  UdpService({this.espIp = '192.168.4.1', this.espPort = 4210});

  RawDatagramSocket? _socket;
  bool   _connected = false;
  bool   get isConnected => _connected;
  int    _latencyMs = 0;
  int    get latencyMs => _latencyMs;
  String _mode = 'IDLE';
  String get mode => _mode;

  Timer?    _keepaliveTimer;
  Timer?    _timeoutTimer;
  DateTime? _lastPingSent;
  DateTime? _lastPongReceived;

  void Function(TelemetryData)?  onTelemetry;
  void Function(bool)?           onConnectionChanged;
  void Function(String)?         onError;

  Future<bool> connect() async {
    try {
      _socket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4, 0);
      _socket!.listen(_onData);
      _send('P\n');
      _lastPingSent = DateTime.now();
      _keepaliveTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) { _lastPingSent = DateTime.now(); _send('P\n'); },
      );
      _timeoutTimer = Timer.periodic(
        const Duration(seconds: 2), (_) => _checkTimeout(),
      );
      await Future.delayed(const Duration(milliseconds: 600));
      if (_lastPongReceived != null) {
        _connected = true;
        onConnectionChanged?.call(true);
        return true;
      }
      _send('P\n');
      await Future.delayed(const Duration(milliseconds: 600));
      _connected = _lastPongReceived != null;
      onConnectionChanged?.call(_connected);
      return _connected;
    } catch (_) {
      _connected = false;
      onConnectionChanged?.call(false);
      return false;
    }
  }

  void disconnect() {
    _keepaliveTimer?.cancel();
    _timeoutTimer?.cancel();
    _socket?.close();
    _socket = null;
    _connected = false;
    _lastPongReceived = null;
    onConnectionChanged?.call(false);
  }

  void _send(String data) {
    try {
      _socket?.send(
          utf8.encode(data), InternetAddress(espIp), espPort);
    } catch (_) {}
  }

  void sendDrive(int throttle, int steering) =>
      _send('D,$throttle,$steering\n');

  void sendFly(int throttle, int yaw, int pitch, int roll) =>
      _send('F,$throttle,$yaw,$pitch,$roll\n');

  void sendMode(String mode) {
    _mode = mode;
    _send('M,$mode\n');
  }

  void sendEmergencyStop() {
    _send('E\n');
    _mode = 'IDLE';
  }

  void sendAmbient(String mode, int r, int g, int b, int brightness) =>
      _send('A,$mode,$r,$g,$b,$brightness\n');

  void _onData(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final dg = _socket?.receive();
    if (dg == null) return;
    final data = utf8.decode(dg.data).trim();
    _lastPongReceived = DateTime.now();
    if (_lastPingSent != null) {
      _latencyMs = _lastPongReceived!
          .difference(_lastPingSent!).inMilliseconds;
    }
    if (!_connected) {
      _connected = true;
      onConnectionChanged?.call(true);
    }
    if (data.startsWith('T,')) {
      final parts = data.substring(2).split(',');
      if (parts.length >= 6) {
        onTelemetry?.call(TelemetryData(
          battMv:       int.tryParse(parts[0]) ?? 11400,
          mode:         parts[1],
          throttle:     int.tryParse(parts[2]) ?? 0,
          steering:     int.tryParse(parts[3]) ?? 0,
          espConnected: (int.tryParse(parts[4]) ?? 0) == 1,
          battLow:      (int.tryParse(parts[5]) ?? 0) == 1,
          latencyMs:    _latencyMs,
        ));
      }
    }
    if (data.startsWith('ERR,')) {
      onError?.call(data.substring(4));
    }
  }

  void _checkTimeout() {
    if (_lastPongReceived == null) return;
    if (DateTime.now().difference(_lastPongReceived!).inMilliseconds > 3000
        && _connected) {
      _connected = false;
      onConnectionChanged?.call(false);
    }
  }
}
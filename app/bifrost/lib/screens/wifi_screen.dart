import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/udp_service.dart';

class WifiScreen extends StatefulWidget {
  final UdpService udp;
  final void Function(String) onNavigate;
  const WifiScreen(
      {super.key, required this.udp, required this.onNavigate});
  @override
  State<WifiScreen> createState() => _WifiScreenState();
}

class _WifiScreenState extends State<WifiScreen> {
  int _step = 0;

  Future<void> _connect() async {
    setState(() => _step = 1);
    final ok = await widget.udp.connect();
    setState(() => _step = ok ? 2 : 3);
  }

  void _disconnect() {
    widget.udp.disconnect();
    setState(() => _step = 0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              IconButton(
                icon: const Icon(Icons.arrow_back,
                    color: AppTheme.blue, size: 18),
                onPressed: () => widget.onNavigate('home'),
              ),
              const Spacer(),
              Text('WiFi UDP', style: AppTheme.raj(size: 14)),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
            const SizedBox(height: 14),
            _infoCard(),
            const SizedBox(height: 14),
            if (_step < 2) ...[
              _stepTile(1, 'Open Android WiFi settings',
                  'Settings → WiFi', _step >= 1),
              const SizedBox(height: 6),
              _stepTile(2, 'Connect to VALKYRIE_AP',
                  'Password: kr4tos2024', _step >= 1),
              const SizedBox(height: 6),
              _stepTile(3, 'Tap Connect below',
                  'UDP 192.168.4.1:4210', _step >= 2),
              const SizedBox(height: 16),
            ],
            if (_step == 2) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.greenDim,
                  border: Border.all(color: AppTheme.greenBorder),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  const Icon(Icons.check_circle,
                      color: AppTheme.green, size: 20),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment:
                  CrossAxisAlignment.start, children: [
                    Text('CONNECTED',
                        style: AppTheme.raj(
                            size: 14, color: AppTheme.green)),
                    Text('Latency: ${widget.udp.latencyMs}ms',
                        style: AppTheme.mono(
                            size: 9, color: AppTheme.green)),
                  ]),
                ]),
              ),
              const SizedBox(height: 10),
              _btn('► CONTROLLER', AppTheme.green,
                  AppTheme.greenBorder,
                  () => widget.onNavigate('controller')),
              const SizedBox(height: 8),
            ],
            if (_step == 3) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.red.withOpacity(0.1),
                  border: Border.all(
                      color: AppTheme.red.withOpacity(0.4)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('CONNECTION FAILED — Check WiFi',
                    style: AppTheme.mono(
                        size: 9, color: AppTheme.red)),
              ),
              const SizedBox(height: 10),
            ],
            if (_step != 2)
              _btn(
                _step == 1 ? '● CONNECTING...'
                    : _step == 3 ? '⟳ RETRY'
                    : '⟳ CONNECT TO VALKYRIE',
                AppTheme.blue, AppTheme.blueBorder,
                _step == 1 ? null : _connect,
              ),
            if (_step == 2)
              _btn('DISCONNECT', AppTheme.red,
                  AppTheme.red.withOpacity(0.3), _disconnect),
          ],
        ),
      ),
    );
  }

  Widget _infoCard() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.card,
      border: Border.all(color: AppTheme.blueBorder),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(children: [
      _row('SSID',      'VALKYRIE_AP'),
      _row('PASSWORD',  'kr4tos2024'),
      _row('IP',        '192.168.4.1'),
      _row('PORT',      '4210'),
      _row('PROTOCOL',  'UDP · 60Hz'),
    ]),
  );

  Widget _row(String l, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(l, style: AppTheme.mono(size: 9, color: AppTheme.dim)),
        Text(v, style: AppTheme.mono(size: 9, color: AppTheme.blue)),
      ],
    ),
  );

  Widget _stepTile(int n, String t, String s, bool done) =>
      Container(
        padding: const EdgeInsets.symmetric(
            horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: done ? AppTheme.greenDim : AppTheme.card,
          border: Border.all(
              color: done ? AppTheme.greenBorder : AppTheme.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Container(
            width: 22, height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? AppTheme.green : AppTheme.ghost,
            ),
            child: Center(child: done
                ? const Icon(Icons.check, size: 12, color: AppTheme.bg)
                : Text('$n', style: AppTheme.mono(
                size: 10, color: AppTheme.dim))),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(t, style: AppTheme.raj(size: 12,
                color: done ? AppTheme.green : AppTheme.text)),
            Text(s, style: AppTheme.mono(
                size: 7, color: AppTheme.dim)),
          ]),
        ]),
      );

  Widget _btn(String l, Color c, Color bc, VoidCallback? fn) =>
      GestureDetector(
        onTap: fn,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: c.withOpacity(0.1),
            border: Border.all(color: bc),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(child: Text(l,
              style: AppTheme.raj(size: 12, color: c))),
        ),
      );
}
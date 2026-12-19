import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/udp_service.dart';

class CalibrationScreen extends StatelessWidget {
  final UdpService udp;
  final void Function(String) onNavigate;
  const CalibrationScreen(
      {super.key, required this.udp, required this.onNavigate});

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
                    color: AppTheme.yellow, size: 18),
                onPressed: () => onNavigate('home'),
              ),
              const Spacer(),
              Text('CALIBRATION',
                  style: AppTheme.raj(size: 14)),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
            const SizedBox(height: 14),
            _section('SERVO',
                'Arms move automatically.\n'
                '0° = Flight mode\n'
                '55° = Drive mode\n'
                'Controlled by mode switch.'),
            const SizedBox(height: 12),
            _section('ESC THROTTLE RANGE (SimonK)',
                '1. Remove all propellers\n'
                '2. Betaflight Motors tab → slider MAX\n'
                '3. Connect LiPo → wait for high beep\n'
                '4. Slider to MIN → wait for beeps\n'
                '5. Disconnect LiPo'),
            const SizedBox(height: 12),
            _section('ACCELEROMETER',
                'Place VALKYRIE flat on level surface.\n'
                'Run calibration in Betaflight Setup tab.'),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, String body) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.card,
      border: Border.all(color: AppTheme.border),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: AppTheme.mono(
                size: 8, color: AppTheme.dim)),
        const SizedBox(height: 8),
        Text(body,
            style: AppTheme.mono(
                size: 9, color: AppTheme.muted)),
      ],
    ),
  );
}
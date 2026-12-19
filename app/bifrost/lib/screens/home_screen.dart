import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/udp_service.dart';

class HomeScreen extends StatelessWidget {
  final UdpService udp;
  final void Function(String) onNavigate;

  const HomeScreen({super.key, required this.udp, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final items = [
      _Item('📶', 'CONNECT',     'WiFi UDP setup',       AppTheme.blue,   'wifi'),
      _Item('🕹️', 'CONTROLLER',  'Drive & fly',          AppTheme.green,  'controller'),
      _Item('💡', 'LIGHTING',    'Ambient LED control',  AppTheme.yellow, 'ambient'),
      _Item('ℹ️', 'ABOUT',       'Team KR4TOS',          AppTheme.dim,    'about'),
    ];

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            // ── Header ──
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('BIFROST', style: AppTheme.raj(size: 24)),
                    Text('VALKYRIE CONTROL SYSTEM',
                        style: AppTheme.mono(size: 9, color: AppTheme.dim)),
                  ],
                ),
                // Connection bubble
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: udp.isConnected
                        ? AppTheme.greenDim
                        : const Color(0x20FF3333),
                    border: Border.all(
                      color: udp.isConnected
                          ? AppTheme.greenBorder
                          : AppTheme.red.withOpacity(0.5),
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6, height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: udp.isConnected
                              ? AppTheme.green
                              : AppTheme.red,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        udp.isConnected ? 'VALKYRIE' : 'NOT CONNECTED',
                        style: AppTheme.mono(
                          size: 9,
                          color: udp.isConnected
                              ? AppTheme.green
                              : AppTheme.red,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // ── Navigation ──
            Text('NAVIGATION',
                style: AppTheme.mono(size: 8, color: AppTheme.dim)),
            const SizedBox(height: 8),
            ...items.map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: GestureDetector(
                onTap: () => onNavigate(item.page),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.card,
                    border: Border.all(color: AppTheme.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Text(item.icon,
                          style: const TextStyle(fontSize: 20)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.label,
                                style: AppTheme.raj(
                                    size: 14, color: item.color)),
                            Text(item.sub,
                                style: AppTheme.mono(
                                    size: 8, color: AppTheme.dim)),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right,
                          color: item.color, size: 18),
                    ],
                  ),
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }
}

class _Item {
  final String icon, label, sub, page;
  final Color color;
  _Item(this.icon, this.label, this.sub, this.color, this.page);
}
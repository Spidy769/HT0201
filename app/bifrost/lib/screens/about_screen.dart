import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AboutScreen extends StatelessWidget {
  final void Function(String) onNavigate;
  const AboutScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final team = [
      _M('Parth Parida',     '1RV25CI121',   'B.E. CSE (AIML)',
          'APEX Dev', AppTheme.green,
          'Main lead. App development and integration.'),
      _M('Agrim Bhutani',    'RVCE25BAI020', 'B.E. CSE (AIML)',
          'CORE Dev', AppTheme.blue,
          'Circuit design and codes.'),
      _M('Sujay Simha',      '1RV25ME100',   'B.E. Mechanical',
          'FLUX Dev', AppTheme.yellow,
          'Assembly, mathematics and circuitry.'),
      _M('Guru Charan A.J.', '1RV25ME039',   'B.E. Mechanical',
          'FORGE Dev', AppTheme.purple,
          'Main frame design and assembly.'),
      _M('Manav Diyan T.M.', '1RV25ME061',   'B.E. Mechanical',
          'ATLAS Dev', AppTheme.orange,
          'Designing and documentation.'),
    ];

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            // Header
            Row(children: [
              IconButton(
                icon: const Icon(Icons.arrow_back,
                    color: AppTheme.dim, size: 20),
                onPressed: () => onNavigate('home'),
              ),
              const Spacer(),
              Text('ABOUT', style: AppTheme.raj(size: 18)),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
            const SizedBox(height: 14),

            // Logo + title
            Center(child: Column(children: [
              const Text('⚡', style: TextStyle(fontSize: 52)),
              const SizedBox(height: 10),
              Text('BIFROST', style: AppTheme.raj(size: 34)),
              const SizedBox(height: 4),
              Text('v3.0.0 · SEMESTER 3',
                  style: AppTheme.mono(
                      size: 12, color: AppTheme.dim)),
              const SizedBox(height: 4),
              Text('Control app for Project VALKYRIE',
                  style: AppTheme.mono(
                      size: 11, color: AppTheme.muted)),
            ])),
            const SizedBox(height: 20),

            // Project info
            _card(Column(children: [
              _row('ROBOT',  'VALKYRIE'),
              _row('TEAM',   'KR4TOS'),
              _row('TYPE',   'Hybrid Drive-Fly'),
              _row('TOPIC',  'Wireless Transmission Control'),
              _row('COLLEGE','RV College of Engineering'),
            ])),
            const SizedBox(height: 16),

            Text('TEAM KR4TOS',
                style: AppTheme.mono(
                    size: 11, color: AppTheme.dim)),
            const SizedBox(height: 10),

            // Team members
            ...team.map((m) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.card,
                  border: Border.all(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  // Color bar
                  Container(
                    width: 4, height: 108,
                    decoration: BoxDecoration(
                      color: m.color,
                      borderRadius: const BorderRadius.only(
                        topLeft:    Radius.circular(12),
                        bottomLeft: Radius.circular(12),
                      ),
                    ),
                  ),
                  Expanded(child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Name + tag row
                        Row(
                          mainAxisAlignment:
                          MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                Text(m.name,
                                    style: AppTheme.raj(
                                        size: 16)),
                                Text(m.usn,
                                    style: AppTheme.mono(
                                        size: 10,
                                        color: AppTheme.dim)),
                              ],
                            ),
                            Container(
                              padding:
                              const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: m.color
                                    .withOpacity(0.12),
                                border: Border.all(
                                    color: m.color
                                        .withOpacity(0.4)),
                                borderRadius:
                                BorderRadius.circular(6),
                              ),
                              child: Text(m.tag,
                                  style: AppTheme.mono(
                                      size: 10,
                                      color: m.color,
                                      weight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(m.branch,
                            style: AppTheme.mono(
                                size: 10, color: m.color)),
                        const SizedBox(height: 6),
                        Text(m.desc,
                            style: AppTheme.mono(
                                size: 11,
                                color: AppTheme.muted)),
                      ],
                    ),
                  )),
                ]),
              ),
            )),

            const SizedBox(height: 10),
            _card(Center(
              child: Text(
                'Built with Flutter · ESP32 · Betaflight\n'
                'WiFi UDP · SpeedyBee F405 Mini · SBUS',
                textAlign: TextAlign.center,
                style: AppTheme.mono(
                    size: 11, color: AppTheme.dim),
              ),
            )),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _card(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.card,
      border: Border.all(color: AppTheme.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );

  Widget _row(String l, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(l, style: AppTheme.mono(
            size: 11, color: AppTheme.dim)),
        Text(v, style: AppTheme.mono(size: 11)),
      ],
    ),
  );
}

class _M {
  final String name, usn, branch, tag, desc;
  final Color color;
  _M(this.name, this.usn, this.branch, this.tag,
      this.color, this.desc);
}
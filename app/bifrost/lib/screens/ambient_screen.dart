import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/udp_service.dart';

class AmbientScreen extends StatefulWidget {
  final UdpService udp;
  final void Function(String) onNavigate;
  const AmbientScreen(
      {super.key, required this.udp, required this.onNavigate});
  @override
  State<AmbientScreen> createState() => _AmbientScreenState();
}

class _AmbientScreenState extends State<AmbientScreen> {
  String _mode    = 'STATIC';
  double _r       = 0;
  double _g       = 0;
  double _b       = 180;
  double _bright  = 200;
  bool   _applied = false;

  static const _modes = ['STATIC','BREATH','PULSE','RAINBOW'];
  static const _icons = {
    'STATIC':'◼','BREATH':'〜','PULSE':'◉','RAINBOW':'◈'
  };

  void _apply() {
    widget.udp.sendAmbient(
        _mode, _r.round(), _g.round(), _b.round(), _bright.round());
    setState(() => _applied = true);
  }

  @override
  Widget build(BuildContext context) {
    final previewColor = _mode == 'RAINBOW'
        ? Colors.purple
        : Color.fromRGBO(
            (_r * _bright / 255).round(),
            (_g * _bright / 255).round(),
            (_b * _bright / 255).round(), 1);

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Row(children: [
              IconButton(
                icon: const Icon(Icons.arrow_back,
                    color: AppTheme.yellow, size: 20),
                onPressed: () => widget.onNavigate('home'),
              ),
              const Spacer(),
              Text('💡 LIGHTING',
                  style: AppTheme.raj(
                      size: 14, color: AppTheme.yellow)),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
            const SizedBox(height: 14),

            Text('AMBIENT MODE',
                style: AppTheme.mono(size: 8, color: AppTheme.dim)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2, shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8, crossAxisSpacing: 8,
              childAspectRatio: 3,
              children: _modes.map((m) => GestureDetector(
                onTap: () => setState((){_mode=m;_applied=false;}),
                child: Container(
                  decoration: BoxDecoration(
                    color: _mode == m
                        ? AppTheme.yellow.withOpacity(0.1)
                        : AppTheme.card,
                    border: Border.all(
                      color: _mode == m
                          ? AppTheme.yellow.withOpacity(0.6)
                          : AppTheme.border,
                      width: _mode == m ? 1.5 : 1,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_icons[m]!, style: TextStyle(
                          fontSize: 16,
                          color: _mode==m
                              ? AppTheme.yellow
                              : AppTheme.dim)),
                      const SizedBox(width: 8),
                      Text(m, style: AppTheme.mono(size: 9,
                          color: _mode==m
                              ? AppTheme.yellow
                              : AppTheme.dim)),
                    ],
                  ),
                ),
              )).toList(),
            ),
            const SizedBox(height: 14),

            // Preview swatch
            Container(
              height: 56,
              decoration: BoxDecoration(
                color: previewColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.border),
              ),
              child: Center(child: Text('PREVIEW',
                  style: AppTheme.mono(size: 8,
                      color: Colors.white.withOpacity(0.4)))),
            ),
            const SizedBox(height: 14),

            if (_mode != 'RAINBOW') ...[
              _card('COLOR', Column(children: [
                _slider('RED',   _r,
                    (v){setState((){_r=v;_applied=false;});},
                    const Color(0xFFFF4444)),
                const SizedBox(height: 10),
                _slider('GREEN', _g,
                    (v){setState((){_g=v;_applied=false;});},
                    const Color(0xFF44FF44)),
                const SizedBox(height: 10),
                _slider('BLUE',  _b,
                    (v){setState((){_b=v;_applied=false;});},
                    const Color(0xFF4488FF)),
              ])),
              const SizedBox(height: 10),
            ],

            _card('BRIGHTNESS', _slider('BRIGHTNESS', _bright,
                (v){setState((){_bright=v;_applied=false;});},
                AppTheme.yellow)),
            const SizedBox(height: 14),

            GestureDetector(
              onTap: _apply,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: _applied
                      ? AppTheme.green.withOpacity(0.1)
                      : AppTheme.yellow.withOpacity(0.1),
                  border: Border.all(
                    color: _applied
                        ? AppTheme.green.withOpacity(0.6)
                        : AppTheme.yellow.withOpacity(0.6),
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(child: Text(
                  _applied ? '✓  APPLIED' : '▶  APPLY LIGHTING',
                  style: AppTheme.raj(size: 14,
                      color: _applied
                          ? AppTheme.green
                          : AppTheme.yellow),
                )),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(String title, Widget child) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.card,
      border: Border.all(color: AppTheme.border),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [
      Text(title, style: AppTheme.mono(size: 8, color: AppTheme.dim)),
      const SizedBox(height: 10),
      child,
    ]),
  );

  Widget _slider(String label, double val,
      ValueChanged<double> fn, Color track) {
    return Row(children: [
      SizedBox(width: 80,
          child: Text(label, style: AppTheme.mono(
              size: 8, color: AppTheme.dim))),
      Expanded(child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor:   track,
          inactiveTrackColor: AppTheme.ghost,
          thumbColor:         track,
        ),
        child: Slider(min: 0, max: 255,
            value: val, onChanged: fn),
      )),
      SizedBox(width: 32, child: Text(val.round().toString(),
          textAlign: TextAlign.right,
          style: AppTheme.mono(size: 9))),
    ]);
  }
}
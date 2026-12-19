import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../theme/app_theme.dart';
import '../services/udp_service.dart';

class ControllerScreen extends StatefulWidget {
  final UdpService udp;
  final String mode;
  final void Function(String) onModeChanged;
  final void Function(String) onNavigate;

  const ControllerScreen({
    super.key,
    required this.udp,
    required this.mode,
    required this.onModeChanged,
    required this.onNavigate,
  });

  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen> {
  late String _mode;
  int  _armAngle     = 0;
  bool _transitioning = false;

  // Flight — throttleY: 0.0=zero throttle, 1.0=full throttle
  double _throttleY   = 0;
  double _yaw         = 0;
  double _rollPitchX  = 0;
  double _rollPitchY  = 0;

  // Drive
  bool _fwd = false, _back = false, _left = false, _right = false;

  // Telemetry
  int    _battPct   = 69;
  double _battVolts = 11.4;
  bool   _battLow   = false;
  int    _distanceM = 0;

  // Toast
  String? _toast;
  Timer?  _toastTimer;

  // E-stop hold
  Timer?  _holdTimer;
  double  _holdProgress = 0;
  bool    _holding      = false;

  // Disconnect hold
  Timer?  _disconnectHoldTimer;
  double  _disconnectHoldProgress = 0;
  bool    _disconnectHolding      = false;
  bool    _showDisconnectDialog   = false;

  Timer? _sendTimer;

  @override
  void initState() {
    super.initState();
    _mode     = widget.mode;
    _armAngle = _mode == 'DRIVE' ? 55 : 0;
    WakelockPlus.enable();

    widget.udp.onTelemetry = (t) {
      if (!mounted) return;
      setState(() {
        _battPct   = t.battPct.round();
        _battVolts = t.battVolts;
        _battLow   = t.battLow;
      });
    };

    widget.udp.onError = (reason) {
      if (!mounted) return;
      _showToast(reason == 'THROTTLE_NOT_ZERO'
          ? '⚠ Lower throttle before switching to Drive'
          : reason == 'MOTORS_NOT_STOPPED'
          ? '⚠ Stop motors before switching to Flight'
          : '⚠ Mode switch rejected');
    };

    _sendTimer = Timer.periodic(
        const Duration(milliseconds: 16), (_) => _sendCommand());
  }

  @override
  void dispose() {
    _sendTimer?.cancel();
    _toastTimer?.cancel();
    _holdTimer?.cancel();
    _disconnectHoldTimer?.cancel();
    WakelockPlus.disable();
    widget.udp.onTelemetry = null;
    widget.udp.onError = null;
    super.dispose();
  }

  void _showToast(String msg) {
    setState(() => _toast = msg);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2500),
        () { if (mounted) setState(() => _toast = null); });
  }

  void _sendCommand() {
    if (!widget.udp.isConnected) return;
    if (_mode == 'FLY') {
      // throttleY: 0.0 -> 1000μs (min), 1.0 -> 2000μs (max)
      final thr   = (1000 + _throttleY * 1000).round().clamp(1000, 2000);
      final yaw   = (1500 + _yaw * 500).round().clamp(1000, 2000);
      final roll  = (1500 + _rollPitchX * 500).round().clamp(1000, 2000);
      final pitch = (1500 + _rollPitchY * -500).round().clamp(1000, 2000);
      widget.udp.sendFly(thr, yaw, pitch, roll);
    } else if (_mode == 'DRIVE') {
      final thr = _fwd ? 200 : _back ? -200 : 0;
      final str = _right ? 150 : _left ? -150 : 0;
      widget.udp.sendDrive(thr, str);
    }
  }

  // ── Mode switch ──────────────────────────────────────────
  void _requestSwitch() {
    showDialog(
      context: context,
      builder: (_) {
        final color = _mode == 'DRIVE' ? AppTheme.blue : AppTheme.green;
        return AlertDialog(
          backgroundColor: AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: color.withOpacity(0.4)),
          ),
          title: Text(
            _mode == 'DRIVE' ? 'SWITCH TO FLIGHT?' : 'SWITCH TO DRIVE?',
            style: AppTheme.raj(size: 16, color: color),
            textAlign: TextAlign.center,
          ),
          content: Text(
            _mode == 'DRIVE'
                ? 'Ensure area is clear.\nProps will activate.\nArms fold to 0°.'
                : 'Props will de-activate.\nArms extend to 55°.',
            style: AppTheme.mono(size: 10, color: AppTheme.dim),
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('CANCEL',
                  style: AppTheme.raj(size: 12, color: AppTheme.dim)),
            ),
            TextButton(
              onPressed: () { Navigator.pop(context); _doSwitch(); },
              child: Text('CONFIRM',
                  style: AppTheme.raj(size: 12, color: color)),
            ),
          ],
        );
      },
    );
  }

  void _doSwitch() {
    if (_transitioning) return;
    setState(() => _transitioning = true);
    final next   = _mode == 'DRIVE' ? 'FLY' : 'DRIVE';
    final target = next == 'FLY' ? 0 : 55;
    final step   = next == 'FLY' ? -2 : 2;
    widget.udp.sendMode(next);
    Timer.periodic(const Duration(milliseconds: 18), (timer) {
      setState(() {
        _armAngle = next == 'FLY'
            ? max(0, _armAngle + step)
            : min(55, _armAngle + step);
      });
      if (_armAngle == target) {
        timer.cancel();
        setState(() { _mode = next; _transitioning = false; });
        widget.onModeChanged(next);
      }
    });
  }

  // ── E-stop hold ──────────────────────────────────────────
  void _startHold() {
    if (_holding) return;
    setState(() { _holding = true; _holdProgress = 0; });
    _holdTimer = Timer.periodic(const Duration(milliseconds: 60), (t) {
      setState(() => _holdProgress += 4);
      if (_holdProgress >= 100) {
        t.cancel();
        setState(() { _holding = false; _holdProgress = 0; });
        widget.udp.sendEmergencyStop();
        setState(() {
          _mode = 'FLY';
          _throttleY = _yaw = _rollPitchX = _rollPitchY = 0;
          _fwd = _back = _left = _right = false;
          _armAngle = 0;
        });
        _showToast('⛔ EMERGENCY STOP — ALL MOTORS KILLED');
      }
    });
  }

  void _cancelHold() {
    _holdTimer?.cancel();
    setState(() { _holding = false; _holdProgress = 0; });
  }

  // ── Disconnect hold ───────────────────────────────────────
  void _startDisconnectHold() {
    if (_disconnectHolding) return;
    setState(() { _disconnectHolding = true; _disconnectHoldProgress = 0; });
    _disconnectHoldTimer = Timer.periodic(
      const Duration(milliseconds: 100), (t) {
        setState(() => _disconnectHoldProgress += 5);
        if (_disconnectHoldProgress >= 100) {
          t.cancel();
          setState(() {
            _disconnectHolding = false;
            _disconnectHoldProgress = 0;
            _showDisconnectDialog = true;
          });
        }
      },
    );
  }

  void _cancelDisconnectHold() {
    _disconnectHoldTimer?.cancel();
    setState(() {
      _disconnectHolding = false;
      _disconnectHoldProgress = 0;
    });
  }

  // ── Yaw spring-back ──────────────────────────────────────
  void _yawSpringBack() {
    double cur = _yaw;
    Timer.periodic(const Duration(milliseconds: 16), (t) {
      cur *= 0.75;
      if (cur.abs() < 0.02) { cur = 0; t.cancel(); }
      if (mounted) setState(() => _yaw = cur);
    });
  }

  Color get _color => _mode == 'DRIVE' ? AppTheme.green : AppTheme.blue;

  // ════════════════════════════════════════════════════════
  // BUILD
  // ════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(children: [
        // ── Main layout
        Column(children: [
          _buildTopBar(),
          Expanded(child: Row(children: [
            Expanded(child: _buildLeftZone()),
            SizedBox(
              width: MediaQuery.of(context).size.width < 700 ? 200 : 235,
              child: _buildCenterPanel(),
            ),
            Expanded(child: _buildRightZone()),
          ])),
        ]),

        // ── Toast
        if (_toast != null)
          Positioned(
            bottom: 12, left: 0, right: 0,
            child: Center(child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xF0080810),
                border: Border.all(color: AppTheme.ghost),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_toast!,
                  style: AppTheme.mono(
                      size: 9, color: AppTheme.muted)),
            )),
          ),

        // ── Disconnect dialog
        if (_showDisconnectDialog)
          Container(
            color: Colors.black.withOpacity(0.85),
            child: Center(
              child: Container(
                width: 260,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  border: Border.all(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('📡',
                        style: TextStyle(fontSize: 32)),
                    const SizedBox(height: 10),
                    Text('DISCONNECT?',
                        style: AppTheme.raj(
                            size: 16, color: AppTheme.text)),
                    const SizedBox(height: 8),
                    Text(
                      'This will disconnect from\nVALKYRIE and return to\nthe home screen.',
                      textAlign: TextAlign.center,
                      style: AppTheme.mono(
                          size: 9, color: AppTheme.dim),
                    ),
                    const SizedBox(height: 20),
                    Row(children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() =>
                              _showDisconnectDialog = false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 10),
                            decoration: BoxDecoration(
                              color: AppTheme.card,
                              border: Border.all(
                                  color: AppTheme.border),
                              borderRadius:
                              BorderRadius.circular(8),
                            ),
                            child: Center(child: Text('STAY',
                                style: AppTheme.raj(
                                    size: 13,
                                    color: AppTheme.dim))),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() =>
                            _showDisconnectDialog = false);
                            widget.udp.disconnect();
                            widget.onNavigate('home');
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0x402A0808),
                              border: Border.all(
                                color: AppTheme.red
                                    .withOpacity(0.6),
                              ),
                              borderRadius:
                              BorderRadius.circular(8),
                            ),
                            child: Center(child: Text(
                                'DISCONNECT',
                                style: AppTheme.raj(
                                    size: 13,
                                    color: AppTheme.red))),
                          ),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════
  // TOP BAR
  // ════════════════════════════════════════════════════════
  Widget _buildTopBar() {
    final battColor = _battLow ? AppTheme.red
        : _battPct > 40 ? AppTheme.green : AppTheme.yellow;

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppTheme.bg,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(children: [

        // ── VALKYRIE pill — tap and hold to disconnect
        GestureDetector(
          onTapDown:   (_) => _startDisconnectHold(),
          onTapUp:     (_) => _cancelDisconnectHold(),
          onTapCancel: ()  => _cancelDisconnectHold(),
          child: Stack(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: _disconnectHolding
                    ? const Color(0xFF0A1A0A)
                    : AppTheme.greenDim,
                border: Border.all(
                  color: _disconnectHolding
                      ? AppTheme.green.withOpacity(0.8)
                      : AppTheme.greenBorder,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 6, height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _disconnectHolding
                        ? AppTheme.yellow
                        : AppTheme.green,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _disconnectHolding
                      ? 'HOLD ${_disconnectHoldProgress.round()}%'
                      : 'VALKYRIE',
                  style: AppTheme.mono(
                    size: 9,
                    color: _disconnectHolding
                        ? AppTheme.yellow
                        : AppTheme.green,
                  ),
                ),
              ]),
            ),
            if (_disconnectHolding)
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: FractionallySizedBox(
                    widthFactor: _disconnectHoldProgress / 100,
                    alignment: Alignment.centerLeft,
                    child: Container(
                        color: AppTheme.red.withOpacity(0.2)),
                  ),
                ),
              ),
          ]),
        ),

        const SizedBox(width: 6),

        // ── Battery pill
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(
              horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: _battLow
                ? const Color(0x402A0808) : AppTheme.card,
            border: Border.all(
              color: _battLow
                  ? AppTheme.red.withOpacity(0.6)
                  : AppTheme.border,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('⚡', style: TextStyle(fontSize: 10)),
            const SizedBox(width: 4),
            Text('$_battPct%',
                style: AppTheme.raj(size: 11, color: battColor)),
            const SizedBox(width: 4),
            Text('${_battVolts.toStringAsFixed(1)}V',
                style: AppTheme.mono(size: 8, color: AppTheme.dim)),
            const SizedBox(width: 6),
            Container(
              width: 28, height: 6,
              decoration: BoxDecoration(
                  color: AppTheme.ghost,
                  borderRadius: BorderRadius.circular(2)),
              child: FractionallySizedBox(
                widthFactor: _battPct / 100,
                alignment: Alignment.centerLeft,
                child: Container(decoration: BoxDecoration(
                    color: battColor,
                    borderRadius: BorderRadius.circular(2))),
              ),
            ),
          ]),
        ),

        // ── Low battery
        if (_battLow) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0x402A0808),
              border: Border.all(
                  color: AppTheme.red.withOpacity(0.6)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('⚠ LOW BATT',
                style: AppTheme.mono(
                    size: 8, color: AppTheme.red,
                    weight: FontWeight.bold)),
          ),
        ],

        const Spacer(),

        // ── Mode label
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_mode == 'DRIVE' ? '🚗' : '🚁',
                style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 6),
            Text(_mode == 'DRIVE' ? 'DRIVE MODE' : 'FLIGHT MODE',
                style: AppTheme.raj(size: 14, color: _color)),
          ]),
          Text(
            _mode == 'DRIVE'
                ? 'PROPELLERS DE-ACTIVATED'
                : 'PROPELLERS ACTIVE',
            style: AppTheme.mono(size: 7, color: AppTheme.dim),
          ),
        ]),

        const Spacer(),

        const SizedBox(width: 8),
        Text(TimeOfDay.now().format(context),
            style: AppTheme.raj(size: 13)),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════
  // TELEMETRY BAR
  // ════════════════════════════════════════════════════════
  // ════════════════════════════════════════════════════════
  // LEFT ZONE
  // ════════════════════════════════════════════════════════
  Widget _buildLeftZone() {
    return Container(
      decoration: BoxDecoration(
          border: Border(right: BorderSide(
              color: AppTheme.border))),
      child: _mode == 'DRIVE'
          ? Column(children: [
        Expanded(child: _driveBtn('FORWARD', '▲', _fwd,
            onDown: () => setState(() => _fwd = true),
            onUp:   () => setState(() => _fwd = false),
            borderBottom: true)),
        Expanded(child: _driveBtn('BACKWARD', '▼', _back,
            onDown: () => setState(() => _back = true),
            onUp:   () => setState(() => _back = false))),
      ])
          : Column(children: [
        // YAW SLIDER — top
        _YawSlider(
          value: _yaw, color: _color,
          onChanged: (v) => setState(() => _yaw = v),
          onRelease: _yawSpringBack,
        ),
        // THROTTLE — below, bigger
        Expanded(child: Center(child: _ThrottleJoystick(
          throttleY: _throttleY,
          color: _color,
          onChanged: (v) => setState(() => _throttleY = v),
        ))),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════
  // RIGHT ZONE
  // ════════════════════════════════════════════════════════
  Widget _buildRightZone() {
    return Container(
      decoration: BoxDecoration(
          border: Border(left: BorderSide(
              color: AppTheme.border))),
      child: _mode == 'DRIVE'
          ? Row(children: [
        Expanded(child: _driveBtn('LEFT', '◄', _left,
            onDown: () => setState(() => _left = true),
            onUp:   () => setState(() => _left = false),
            borderRight: true)),
        Expanded(child: _driveBtn('RIGHT', '►', _right,
            onDown: () => setState(() => _right = true),
            onUp:   () => setState(() => _right = false))),
      ])
          : _TouchJoystick(
        color: _color,
        onMove: (x, y) => setState(() {
          _rollPitchX = x; _rollPitchY = y;
        }),
      ),
    );
  }

  // ════════════════════════════════════════════════════════
  // CENTER PANEL
  // ════════════════════════════════════════════════════════
  Widget _buildCenterPanel() {
    final armProg = _armAngle / 55.0;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(children: [
        // Arm card
        _centerCard(Column(children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(crossAxisAlignment:
              CrossAxisAlignment.start, children: [
                Text('ARM SPRAWL',
                    style: AppTheme.mono(
                        size: 7, color: AppTheme.dim)),
                Text('$_armAngle°',
                    style: AppTheme.raj(
                        size: 20, color: _color)),
              ]),
              Row(crossAxisAlignment:
              CrossAxisAlignment.end,
                  children: [
                    0.4, 0.65, 0.85, 1.0, 0.85, 0.65, 0.4
                  ].map((h) => Container(
                    width: 3,
                    height: h * 22 * armProg + 3,
                    margin: const EdgeInsets.only(left: 2),
                    decoration: BoxDecoration(
                      color: _color.withOpacity(
                          0.2 + h * 0.6 * armProg),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  )).toList()),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: armProg,
              backgroundColor: AppTheme.ghost,
              valueColor: AlwaysStoppedAnimation(_color),
              minHeight: 3,
            ),
          ),
        ])),
        const SizedBox(height: 5),

        // Stats
        if (_mode == 'DRIVE') ...[
          _statCard('SPEED', '0.0 m/s'),
          const SizedBox(height: 5),
          _statCard('THROTTLE',
              (_fwd || _back) ? 'ACTIVE' : '0%'),
        ] else ...[
          Row(children: [
            Expanded(child: _statCard('THROTTLE',
                '${(_throttleY * 100).round()}%')),
            const SizedBox(width: 5),
            Expanded(child: _statCard('SPEED', '0.0 m/s')),
          ]),
          const SizedBox(height: 5),
          Row(children: [
            Expanded(child: _statCard('ROLL',
                '${(_rollPitchX.abs() * 100).round()}%')),
            const SizedBox(width: 5),
            Expanded(child: _statCard('PITCH',
                '${(_rollPitchY.abs() * 100).round()}%')),
          ]),
        ],

        const Spacer(),

        // Mode switch button
        GestureDetector(
          onTap: _requestSwitch,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: _color.withOpacity(0.1),
              border: Border.all(
                  color: _color.withOpacity(0.5), width: 1.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(child: Text(
              _transitioning ? '···'
                  : _mode == 'DRIVE'
                  ? '▲ SWITCH TO FLIGHT ▲'
                  : '▼ SWITCH TO DRIVE ▼',
              style: AppTheme.raj(size: 11, color: _color),
            )),
          ),
        ),
        const SizedBox(height: 5),

        // E-stop — HOLD to activate
        GestureDetector(
          onTapDown:   (_) => _startHold(),
          onTapUp:     (_) => _cancelHold(),
          onTapCancel: ()  => _cancelHold(),
          child: Stack(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: _holding
                    ? const Color(0x402A0808)
                    : const Color(0xFF1A0808),
                border: Border.all(
                  color: AppTheme.red.withOpacity(
                      _holding ? 0.8 : 0.4),
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: Text(
                _holding
                    ? '■ HOLD ${_holdProgress.round()}%'
                    : '■ HOLD TO E-STOP ■',
                style: AppTheme.raj(
                    size: 11, color: AppTheme.red),
              )),
            ),
            if (_holding)
              Positioned(
                left: 0, top: 0, bottom: 0,
                width: 235 * (_holdProgress / 100),
                child: Container(decoration: BoxDecoration(
                  color: AppTheme.red.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                )),
              ),
          ]),
        ),
      ]),
    );
  }

  // ── Helpers ──────────────────────────────────────────────
  Widget _centerCard(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppTheme.card,
      border: Border.all(color: AppTheme.border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: child,
  );

  Widget _statCard(String label, String value) =>
      _centerCard(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: AppTheme.mono(size: 7, color: AppTheme.dim)),
          Text(value,
              style: AppTheme.raj(size: 16, color: _color)),
        ],
      ));

  Widget _driveBtn(String label, String arrow, bool active, {
    required VoidCallback onDown,
    required VoidCallback onUp,
    bool borderBottom = false,
    bool borderRight  = false,
  }) {
    return GestureDetector(
      onTapDown:   (_) => onDown(),
      onTapUp:     (_) => onUp(),
      onTapCancel: onUp,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        decoration: BoxDecoration(
          color: active
              ? _color.withOpacity(0.15) : AppTheme.card,
          border: Border(
            bottom: borderBottom
                ? BorderSide(color: AppTheme.border)
                : BorderSide.none,
            right: borderRight
                ? BorderSide(color: AppTheme.border)
                : BorderSide.none,
          ),
        ),
        child: Center(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
          Text(arrow, style: TextStyle(fontSize: 32,
              color: active ? _color : AppTheme.dim)),
          const SizedBox(height: 4),
          Text(label, style: AppTheme.mono(size: 10,
              color: active ? _color : AppTheme.dim)),
        ])),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// THROTTLE JOYSTICK
// throttleY: 0.0 = zero (bottom), 1.0 = full (top)
// ══════════════════════════════════════════════════════════
class _ThrottleJoystick extends StatefulWidget {
  final double throttleY;
  final Color  color;
  final ValueChanged<double> onChanged;

  const _ThrottleJoystick({
    required this.throttleY,
    required this.color,
    required this.onChanged,
  });

  @override
  State<_ThrottleJoystick> createState() =>
      _ThrottleJoystickState();
}

class _ThrottleJoystickState
    extends State<_ThrottleJoystick> {
  static const double _size   = 170.0;
  static const double _travel = 60.0;

  double _getVal(Offset localPos, Size boxSize) {
    // bottom = 0%, top = 100%
    final rel = (boxSize.height - localPos.dy) / boxSize.height;
    return rel.clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final pct    = (widget.throttleY * 100).round();
    final active = widget.throttleY > 0.03;
    // thumb position: 0 -> bottom (+travel), 1 -> top (-travel)
    final thumbY = _travel - widget.throttleY * _travel * 2;

    return GestureDetector(
      onVerticalDragUpdate: (d) {
        final box =
            context.findRenderObject() as RenderBox;
        widget.onChanged(
            _getVal(d.localPosition, box.size));
      },
      onPanUpdate: (d) {
        final box =
            context.findRenderObject() as RenderBox;
        widget.onChanged(
            _getVal(d.localPosition, box.size));
      },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // 100% label top
        Text('100%',
            style: AppTheme.mono(
                size: 9,
                color: pct > 80
                    ? widget.color : AppTheme.dim)),
        const SizedBox(height: 4),
        SizedBox(
          width: _size, height: _size,
          child: CustomPaint(
            painter: _ThrottlePainter(
              color:    widget.color,
              thumbY:   thumbY,
              fillPct:  widget.throttleY,
              isActive: active,
            ),
            child: Center(child: Padding(
              padding: EdgeInsets.only(
                  top: thumbY < 0 ? 0 : _size * 0.1),
              child: Text(
                '$pct',
                style: AppTheme.mono(
                    size: 16,
                    color: active
                        ? widget.color : AppTheme.dim,
                    weight: FontWeight.bold),
              ),
            )),
          ),
        ),
        const SizedBox(height: 4),
        // 0% label bottom
        Text(
          active ? 'THR  $pct%' : '0%  —  ZERO',
          style: AppTheme.mono(
              size: 9,
              color: active
                  ? widget.color : AppTheme.dim),
        ),
        const SizedBox(height: 2),
        Text('STICKY',
            style: AppTheme.mono(
                size: 7, color: AppTheme.dim)),
      ]),
    );
  }
}

class _ThrottlePainter extends CustomPainter {
  final Color  color;
  final double thumbY;
  final double fillPct;
  final bool   isActive;

  _ThrottlePainter({
    required this.color,
    required this.thumbY,
    required this.fillPct,
    required this.isActive,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    // Base circle
    canvas.drawCircle(c, r,
        Paint()..color = const Color(0xFF13131E));

    // Fill arc showing throttle level
    if (fillPct > 0.01) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.88),
        pi / 2,
        -fillPct * 2 * pi,
        false,
        Paint()
          ..color = color.withOpacity(0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.18,
      );
    }

    // Border ring
    canvas.drawCircle(c, r,
        Paint()
          ..color = isActive
              ? color.withOpacity(0.5)
              : color.withOpacity(0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);

    // Guide rings
    canvas.drawCircle(c, r * 0.72,
        Paint()
          ..color = color.withOpacity(0.07)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    canvas.drawCircle(c, r * 0.44,
        Paint()
          ..color = color.withOpacity(0.1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);

    // Vertical rail
    canvas.drawLine(
      Offset(c.dx, c.dy - r * 0.62),
      Offset(c.dx, c.dy + r * 0.62),
      Paint()
        ..color = color.withOpacity(0.15)
        ..strokeWidth = 1,
    );

    // Thumb knob
    final tc = Offset(c.dx, c.dy + thumbY);
    canvas.drawCircle(tc, r * 0.18,
        Paint()
          ..color = isActive
              ? color.withOpacity(0.25)
              : const Color(0xFF2A2A4E));
    canvas.drawCircle(tc, r * 0.18,
        Paint()
          ..color = isActive
              ? color.withOpacity(0.9)
              : color.withOpacity(0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant _ThrottlePainter o) =>
      o.thumbY != thumbY ||
      o.fillPct != fillPct ||
      o.isActive != isActive;
}

// ══════════════════════════════════════════════════════════
// YAW SLIDER — snap-back, CENTER text centered
// ══════════════════════════════════════════════════════════
class _YawSlider extends StatelessWidget {
  final double       value;
  final Color        color;
  final ValueChanged<double> onChanged;
  final VoidCallback onRelease;

  const _YawSlider({
    required this.value,
    required this.color,
    required this.onChanged,
    required this.onRelease,
  });

  double _calc(DragUpdateDetails d, BuildContext ctx) {
    final box = ctx.findRenderObject() as RenderBox;
    final x   = (d.localPosition.dx / box.size.width) * 2 - 1;
    return x.clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final isLeft   = value < -0.05;
    final isRight  = value > 0.05;
    final isActive = isLeft || isRight;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(color: AppTheme.border))),
      child: Column(children: [
        SizedBox(
          height: 16,
          child: Stack(alignment: Alignment.center, children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('YAW', style: TextStyle(
                  fontFamily: 'monospace', fontSize: 7,
                  color: Color(0xFF252535),
                  letterSpacing: 2)),
            ),
            if (!isActive)
              Text('CENTER',
                  style: AppTheme.mono(
                      size: 9,
                      color: const Color(0xFF252535),
                      weight: FontWeight.bold))
            else
              Text(
                isLeft
                    ? '◄ L ${(value.abs() * 100).round()}%'
                    : 'R ${(value * 100).round()}% ►',
                style: AppTheme.mono(
                    size: 9, color: color,
                    weight: FontWeight.bold),
              ),
            const Align(
              alignment: Alignment.centerRight,
              child: Text('SNAP-BACK', style: TextStyle(
                  fontFamily: 'monospace', fontSize: 7,
                  color: Color(0xFF252535))),
            ),
          ]),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onHorizontalDragUpdate: (d) =>
              onChanged(_calc(d, context)),
          onHorizontalDragEnd: (_) => onRelease(),
          child: SizedBox(
            height: 20,
            child: CustomPaint(
              size: Size.infinite,
              painter: _YawPainter(
                  value: value, color: color),
            ),
          ),
        ),
      ]),
    );
  }
}

// ══════════════════════════════════════════════════════════
// TOUCH-ANYWHERE JOYSTICK (right zone)
// ══════════════════════════════════════════════════════════
class _TouchJoystick extends StatefulWidget {
  final Color color;
  final void Function(double x, double y) onMove;
  const _TouchJoystick(
      {required this.color, required this.onMove});
  @override
  State<_TouchJoystick> createState() =>
      _TouchJoystickState();
}

class _TouchJoystickState extends State<_TouchJoystick> {
  Offset? _spawn;
  Offset  _offset = Offset.zero;
  static const double _r = 80;

  void _start(DragStartDetails d) {
    setState(() {
      _spawn  = d.localPosition;
      _offset = Offset.zero;
    });
  }

  void _update(DragUpdateDetails d) {
    if (_spawn == null) return;
    var dx = d.localPosition.dx - _spawn!.dx;
    var dy = d.localPosition.dy - _spawn!.dy;
    final dist = sqrt(dx * dx + dy * dy);
    if (dist > _r) {
      dx = dx / dist * _r;
      dy = dy / dist * _r;
    }
    setState(() => _offset = Offset(dx, dy));
    widget.onMove(dx / _r, dy / _r);
  }

  void _end(DragEndDetails _) {
    widget.onMove(0, 0);
    setState(() { _offset = Offset.zero; _spawn = null; });
  }

  @override
  Widget build(BuildContext context) {
    final isActive =
        _offset.dx.abs() > 6 || _offset.dy.abs() > 6;
    return GestureDetector(
      onPanStart:  _start,
      onPanUpdate: _update,
      onPanEnd:    _end,
      child: Container(
        color: Colors.transparent,
        child: Stack(children: [
          if (_spawn == null)
            Center(child: Text(
              'TOUCH\nANYWHERE\n(SNAP-BACK)',
              textAlign: TextAlign.center,
              style: AppTheme.mono(
                  size: 9,
                  color: const Color(0xFF161622)),
            )),
          if (_spawn != null) ...[
            Positioned(
              left:  _spawn!.dx - _r * 1.2,
              top:   _spawn!.dy - _r * 1.2,
              child: Container(
                width: _r * 2.4, height: _r * 2.4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF13131E),
                  border: Border.all(
                    color: isActive
                        ? widget.color.withOpacity(0.3)
                        : const Color(0x601A1A28),
                  ),
                ),
              ),
            ),
            Positioned(
              left: _spawn!.dx + _offset.dx - 24,
              top:  _spawn!.dy + _offset.dy - 24,
              child: Container(
                width: 60, height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1E1E2E),
                  border: Border.all(
                    color: isActive
                        ? widget.color.withOpacity(0.5)
                        : const Color(0xFF252535),
                  ),
                ),
                child: Center(child: Container(
                  width: 7, height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isActive
                        ? widget.color
                        : const Color(0xFF2A2A3E),
                  ),
                )),
              ),
            ),
          ],
          Positioned(
            bottom: 8, left: 0, right: 0,
            child: Center(child: Text(
              'ROLL · PITCH',
              style: AppTheme.mono(
                  size: 8,
                  color: isActive
                      ? widget.color
                      : const Color(0xFF1E1E2E)),
            )),
          ),
        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════
// PAINTERS
// ══════════════════════════════════════════════════════════
class _YawPainter extends CustomPainter {
  final double value;
  final Color  color;
  _YawPainter({required this.value, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final w  = size.width;
    canvas.drawLine(Offset(0, cy), Offset(w, cy),
        Paint()
          ..color = AppTheme.border
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    canvas.drawLine(
        Offset(w / 2, cy - 5), Offset(w / 2, cy + 5),
        Paint()
          ..color = AppTheme.ghost
          ..strokeWidth = 1);
    if (value.abs() > 0.05) {
      canvas.drawLine(
        Offset(w / 2, cy),
        Offset(w / 2 + value * w / 2, cy),
        Paint()
          ..color = color.withOpacity(0.5)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    final tx = w / 2 + value * w / 2;
    canvas.drawCircle(Offset(tx, cy), 9,
        Paint()..color = const Color(0xFF1E1E2E));
    canvas.drawCircle(Offset(tx, cy), 9,
        Paint()
          ..color = value.abs() > 0.05
              ? color.withOpacity(0.6) : AppTheme.ghost
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant _YawPainter o) =>
      o.value != value;
}
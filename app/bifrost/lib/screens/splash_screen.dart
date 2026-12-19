import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade, _scale;

  @override
  void initState() {
    super.initState();
    _ctrl  = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 1600));
    _fade  = Tween(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl,
          curve: const Interval(0.0, 0.6)));
    _scale = Tween(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl,
          curve: Curves.easeOutBack));
    _ctrl.forward();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Center(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, __) => Opacity(
            opacity: _fade.value,
            child: Transform.scale(
              scale: _scale.value,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('⚡',
                      style: TextStyle(fontSize: 64)),
                  const SizedBox(height: 14),
                  Text('BIFROST',
                      style: AppTheme.raj(size: 40)),
                  const SizedBox(height: 8),
                  Text('TEAM KR4TOS · PROJECT VALKYRIE',
                      style: AppTheme.mono(
                          size: 12, color: AppTheme.dim)),
                  const SizedBox(height: 4),
                  Text('HYBRID DRIVE-FLY ROBOT',
                      style: AppTheme.mono(
                          size: 10, color: AppTheme.ghost)),
                  const SizedBox(height: 36),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (i) =>
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4),
                          child: Container(
                            width: 7, height: 7,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.green,
                            ),
                          ),
                        )),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
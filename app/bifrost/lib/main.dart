import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'services/udp_service.dart';
import 'screens/splash_screen.dart';
import 'screens/home_screen.dart';
import 'screens/wifi_screen.dart';
import 'screens/controller_screen.dart';
import 'screens/ambient_screen.dart';
import 'screens/about_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const BifrostApp());
}

class BifrostApp extends StatelessWidget {
  const BifrostApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BIFROST',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final UdpService _udp = UdpService();
  String _page = 'splash';
  String _mode = 'FLY';

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2800), () {
      if (mounted) setState(() => _page = 'home');
    });
  }

  @override
  void dispose() {
    _udp.disconnect();
    super.dispose();
  }

  void _navigate(String page) {
    setState(() => _page = page);
    if (page == 'controller') {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_page) {
      case 'splash':
        return const SplashScreen();
      case 'home':
        return HomeScreen(udp: _udp, onNavigate: _navigate);
      case 'wifi':
        return WifiScreen(udp: _udp, onNavigate: _navigate);
      case 'controller':
        return ControllerScreen(
          udp: _udp,
          mode: _mode,
          onModeChanged: (m) => setState(() => _mode = m),
          onNavigate: _navigate,
        );
      case 'ambient':
        return AmbientScreen(udp: _udp, onNavigate: _navigate);
      case 'about':
        return AboutScreen(onNavigate: _navigate);
      default:
        return HomeScreen(udp: _udp, onNavigate: _navigate);
    }
  }
}
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'offline.dart';
import 'screens/onboarding.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabasePublishableKey);
  await loadThemeMode();
  runApp(const KivoBusinessApp());
}

class KivoBusinessApp extends StatefulWidget {
  const KivoBusinessApp({super.key});

  @override
  State<KivoBusinessApp> createState() => _KivoBusinessAppState();
}

class _KivoBusinessAppState extends State<KivoBusinessApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    themeMode.addListener(_repaint);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    themeMode.removeListener(_repaint);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _repaint();

  /// Rebuilds every screen with the new colours without losing your place.
  void _repaint() {
    setState(() {});
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  @override
  Widget build(BuildContext context) {
    final system = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    KivoColors.dark = themeMode.value == ThemeMode.dark ||
        (themeMode.value == ThemeMode.system && system == Brightness.dark);
    return MaterialApp(
      title: 'KIVO Business',
      debugShowCheckedModeBanner: false,
      theme: kivoTheme(),
      builder: (context, child) => OfflineGate(child: child!),
      home: const SplashScreen(),
    );
  }
}

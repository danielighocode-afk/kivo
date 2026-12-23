import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'screens/onboarding.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabasePublishableKey);
  runApp(const KivoBusinessApp());
}

class KivoBusinessApp extends StatelessWidget {
  const KivoBusinessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KIVO Business',
      debugShowCheckedModeBanner: false,
      theme: kivoTheme(),
      home: const SplashScreen(),
    );
  }
}

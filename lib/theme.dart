import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class KivoColors {
  /// Set by the app before it builds, so the colours below follow the theme.
  static bool dark = false;

  static const purple = Color(0xFF5B21E6);
  static const navy = Color(0xFF12102A);
  static const blue = Color(0xFF2563EB);
  static const green = Color(0xFF16A34A);
  static const orange = Color(0xFFF59E0B);
  static const red = Color(0xFFDC2626);
  static const grey = Color(0xFF8A879E);

  static Color get background => dark ? const Color(0xFF0E0C1F) : const Color(0xFFF8F7FC);
  static Color get card => dark ? const Color(0xFF1B1836) : Colors.white;
  static Color get text => dark ? const Color(0xFFF3F1FF) : navy;
  static Color get muted => dark ? const Color(0xFFA9A5C4) : const Color(0xFF6B6880);
  static Color get lavender => dark ? const Color(0xFF2B2752) : const Color(0xFFEEE9FF);
  static Color get line => dark ? const Color(0xFF3B3766) : const Color(0xFFD9D4EC);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, purple],
  );
}

const softShadow = [
  BoxShadow(color: Color(0x145B21E6), blurRadius: 18, offset: Offset(0, 6)),
];

/// The person's choice: follow the phone, always light or always dark.
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

Future<void> loadThemeMode() async {
  final saved = (await SharedPreferences.getInstance()).getString('theme');
  themeMode.value =
      ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
}

Future<void> saveThemeMode(ThemeMode mode) async {
  themeMode.value = mode;
  (await SharedPreferences.getInstance()).setString('theme', mode.name);
}

ThemeData kivoTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Jakarta',
    colorScheme: ColorScheme.fromSeed(
      seedColor: KivoColors.purple,
      brightness: KivoColors.dark ? Brightness.dark : Brightness.light,
      primary: KivoColors.purple,
      onPrimary: Colors.white,
      surface: KivoColors.card,
      onSurface: KivoColors.text,
      error: KivoColors.red,
    ),
  );
  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c),
      );
  return base.copyWith(
    scaffoldBackgroundColor: KivoColors.background,
    textTheme: base.textTheme.apply(
      bodyColor: KivoColors.text,
      displayColor: KivoColors.text,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: _SlideFade(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: KivoColors.background,
      foregroundColor: KivoColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: KivoColors.card,
      contentPadding: const EdgeInsets.all(18),
      enabledBorder: border(KivoColors.lavender),
      focusedBorder: border(KivoColors.purple),
      errorBorder: border(KivoColors.red),
      focusedErrorBorder: border(KivoColors.red),
    ),
  );
}

/// New screens slide in slightly while fading.
class _SlideFade extends PageTransitionsBuilder {
  const _SlideFade();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
      Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0.12, 0), end: Offset.zero).animate(curve),
        child: child,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class KivoColors {
  /// Set by the app before it builds, so the colours below follow the theme.
  static bool dark = false;

  static const purple = Color(0xFF8C5CCC);
  static const navy = Color(0xFF1C1C1E);
  static const blue = Color(0xFF2563EB);
  static const green = Color(0xFF16A34A);
  static const orange = Color(0xFFF59E0B);
  static const red = Color(0xFFDC2626);
  static const grey = Color(0xFF8A879E);

  static Color get background => dark ? const Color(0xFF121212) : const Color(0xFFFFFFFF);
  static Color get card => dark ? const Color(0xFF1E1E1E) : Colors.white;
  static Color get text => dark ? const Color(0xFFF5F5F5) : navy;
  static Color get muted => dark ? const Color(0xFFA8A8A8) : const Color(0xFF6B6B6F);
  static Color get lavender => dark ? const Color(0xFF2C2C2C) : const Color(0xFFF0F1F1);
  static Color get line => dark ? const Color(0xFF3D3D3D) : const Color(0xFFE3E4E5);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, purple],
  );
}

const softShadow = [
  BoxShadow(color: Color(0x14000000), blurRadius: 18, offset: Offset(0, 6)),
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
    // Light mode uses plain whites and greys, with no purple tint.
    colorScheme: KivoColors.dark
        ? base.colorScheme
        : base.colorScheme.copyWith(
            surface: Colors.white,
            onSurface: const Color(0xFF1C1C1E),
            onSurfaceVariant: const Color(0xFF6B6B6F),
            surfaceTint: Colors.transparent,
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: Colors.white,
            surfaceContainer: Colors.white,
            surfaceContainerHigh: Colors.white,
            surfaceContainerHighest: const Color(0xFFF0F1F1),
            secondaryContainer: const Color(0xFFF0F1F1),
            onSecondaryContainer: const Color(0xFF1C1C1E),
            outline: const Color(0xFFB9BABD),
            outlineVariant: const Color(0xFFE3E4E5),
          ),
    scaffoldBackgroundColor: KivoColors.background,
    iconTheme: IconThemeData(color: KivoColors.text),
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
      enabledBorder: border(KivoColors.dark ? KivoColors.lavender : KivoColors.line),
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

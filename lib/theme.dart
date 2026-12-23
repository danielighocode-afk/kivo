import 'package:flutter/material.dart';

class KivoColors {
  static const purple = Color(0xFF5B21E6);
  static const navy = Color(0xFF12102A);
  static const lavender = Color(0xFFEEE9FF);
  static const background = Color(0xFFF8F7FC);
  static const muted = Color(0xFF6B6880);
  static const green = Color(0xFF16A34A);
  static const orange = Color(0xFFF59E0B);
  static const red = Color(0xFFDC2626);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, purple],
  );
}

const softShadow = [
  BoxShadow(color: Color(0x145B21E6), blurRadius: 18, offset: Offset(0, 6)),
];

ThemeData kivoTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Jakarta',
    colorScheme: ColorScheme.fromSeed(
      seedColor: KivoColors.purple,
      primary: KivoColors.purple,
      surface: Colors.white,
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
      bodyColor: KivoColors.navy,
      displayColor: KivoColors.navy,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: _SlideFade(),
    }),
    appBarTheme: const AppBarTheme(
      backgroundColor: KivoColors.background,
      foregroundColor: KivoColors.navy,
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
      fillColor: Colors.white,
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

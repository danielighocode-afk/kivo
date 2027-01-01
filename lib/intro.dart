import 'dart:math';
import 'package:flutter/material.dart';
import 'theme.dart';

/// The short welcome over the map on "New delivery": the rider waves, talks,
/// then rides through the city. It plays every time and never takes a tap.
class DeliveryIntro extends StatefulWidget {
  const DeliveryIntro({super.key});

  @override
  State<DeliveryIntro> createState() => _DeliveryIntroState();
}

class _DeliveryIntroState extends State<DeliveryIntro> with SingleTickerProviderStateMixin {
  static const _height = 270.0;
  late final _time = AnimationController(vsync: this, duration: const Duration(seconds: 5));

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    // The pictures load first, so nothing pops in halfway.
    await Future<void>.delayed(Duration.zero);
    for (final name in ['intro_wave.png', 'intro_city.webp', 'intro_scooter.png']) {
      if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
      await precacheImage(AssetImage('assets/images/$name'), context);
    }
    if (mounted) _time.forward();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  /// How far the clock is between two moments, from 0 to 1.
  double _part(double from, double to, [Curve curve = Curves.linear]) =>
      curve.transform(((_time.value - from) / (to - from)).clamp(0.0, 1.0));

  String? get _words {
    final t = _time.value;
    if (t < .10 || t >= .44) return null;
    if (t < .21) return "Let's go!";
    if (t < .33) return 'Send a package';
    return 'Or food?';
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: SizedBox(
          height: _height,
          child: LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: _time,
              builder: (context, _) =>
                  _time.value == 0 || _time.isCompleted ? const SizedBox() : _scene(box.maxWidth),
            ),
          ),
        ),
      );

  Widget _scene(double width) {
    final wave = _part(0, .12, Curves.easeOutBack) - _part(.44, .50, Curves.easeIn);
    final arch = _part(.47, .57, Curves.easeOutCubic) - _part(.92, 1, Curves.easeInCubic);
    final ride = _part(.54, .92, Curves.easeInOutSine);
    final title = _part(.60, .67, Curves.easeOutBack);
    final words = _words;
    final panel = width * .94;
    const cityHeight = 160.0, cityWidth = cityHeight * 1493 / 495;
    return ClipRect(
      child: Stack(children: [
        if (arch > 0)
          Positioned(
            left: width * .03,
            width: panel,
            bottom: -250 * (1 - arch),
            height: 250,
            child: ClipRRect(
              borderRadius:
                  BorderRadius.vertical(top: Radius.elliptical(panel / 2, 130)),
              child: ColoredBox(
                color: KivoColors.purple,
                child: Stack(children: [
                  // The street slides past, so the rider seems to move faster.
                  Positioned(
                    left: -max(0.0, cityWidth - panel) * _part(.47, 1),
                    bottom: 0,
                    child: Image.asset('assets/images/intro_city.webp',
                        width: cityWidth, height: cityHeight),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 42,
                    child: Transform.scale(
                      scale: title,
                      child: const Text('Fast & affordable!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        if (ride > 0 && ride < 1)
          Positioned(
            left: -110 + (width + 110) * ride,
            bottom: 14 - 250 * (1 - arch) + sin(_time.value * 110).abs() * 2,
            child: Image.asset('assets/images/intro_scooter.png', width: 108),
          ),
        if (wave > 0)
          Positioned(
            left: width / 2 - 85,
            bottom: -240 * (1 - wave),
            child: Transform.rotate(
              angle: sin(_time.value * 50) * .025,
              alignment: Alignment.bottomCenter,
              child: Image.asset('assets/images/intro_wave.png', height: 220),
            ),
          ),
        if (words != null)
          Positioned(
            left: 14,
            top: 30,
            width: width / 2 - 70,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(words),
              tween: Tween(begin: .4, end: 1),
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, alignment: Alignment.bottomRight, child: child),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: const BoxDecoration(
                    color: Color(0xFF1C1C1E),
                    borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(22),
                        topRight: Radius.circular(22),
                        bottomLeft: Radius.circular(22),
                        bottomRight: Radius.circular(4))),
                child: Text(words,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ),
          ),
      ]),
    );
  }
}

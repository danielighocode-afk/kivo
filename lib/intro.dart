import 'dart:math';
import 'package:flutter/material.dart';
import 'theme.dart';

/// The short welcome over the map on "New delivery": the rider waves and talks,
/// then a dome shows the street, a scooter passing and a van pulling in. It plays every time and never takes a tap.
class DeliveryIntro extends StatefulWidget {
  const DeliveryIntro({super.key});

  @override
  State<DeliveryIntro> createState() => _DeliveryIntroState();
}

class _DeliveryIntroState extends State<DeliveryIntro> with SingleTickerProviderStateMixin {
  static const _height = 270.0;
  late final _time = AnimationController(vsync: this, duration: const Duration(seconds: 18));

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    // The pictures load first, so nothing pops in halfway.
    await Future<void>.delayed(Duration.zero);
    for (final name in ['intro_wave.png', 'intro_city.webp', 'intro_scooter.png', 'splash_van.png']) {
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

  /// How far the clock is between two moments (in seconds), from 0 to 1.
  double _part(double from, double to, [Curve curve = Curves.linear]) =>
      curve.transform(((_time.value * 18 - from) / (to - from)).clamp(0.0, 1.0));

  String? get _words {
    final t = _time.value * 18;
    if (t < 1.3 || t >= 6.4) return null;
    if (t < 2.8) return "Let's go!";
    if (t < 3.8) return 'Send a package';
    if (t < 4.8) return 'Or food?';
    return 'Or both?';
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

  Widget _title(String text, double size) => Text(text,
      textAlign: TextAlign.center,
      style: TextStyle(
          fontFamily: 'Inter',
          fontSize: size,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: Colors.white));

  Widget _scene(double width) {
    final wave = _part(0, .9, Curves.easeOutBack) - _part(8, 8.5, Curves.easeIn);
    final dome = _part(8, 8.7, Curves.easeOutCubic) - _part(17.5, 18, Curves.easeInCubic);
    // The dome grows taller for the last message.
    final grow = _part(15, 15.6, Curves.easeOutBack);
    final street = _part(8.8, 9.4, Curves.easeOutCubic);
    final pass = _part(11.4, 14.4, Curves.easeInOutSine);
    final van = _part(14.4, 15.6, Curves.easeOutCubic);
    final words = _words;
    final panel = width * .82;
    final domeHeight = 130 + 100 * grow;
    const cityHeight = 100.0, cityWidth = cityHeight * 1493 / 495;
    // Everything in the scene sinks together at the end.
    final sink = -240 * (1 - dome);
    return ClipRect(
      child: Stack(children: [
        if (dome > 0)
          Positioned(
            left: (width - panel) / 2,
            width: panel,
            bottom: sink,
            height: domeHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: KivoColors.purple,
                borderRadius: BorderRadius.vertical(
                    top: Radius.elliptical(panel / 2, domeHeight * .8)),
              ),
            ),
          ),
        if (dome > 0 && grow == 0)
          Positioned(
              left: 0,
              right: 0,
              bottom: 76 + sink,
              child: _title('INTRODUCING\nKIVO Delivery', 17)),
        if (grow > 0)
          Positioned(
              left: 0,
              right: 0,
              bottom: 128 + sink,
              child: Transform.scale(scale: grow, child: _title('Save time\n& money!', 25))),
        if (dome > 0 && street > 0)
          Positioned(
            // The street slides along slowly while the scooter goes by.
            left: -max(0.0, cityWidth - width) * _part(8.8, 18),
            bottom: -cityHeight * (1 - street) + sink,
            child: Image.asset('assets/images/intro_city.webp',
                width: cityWidth, height: cityHeight),
          ),
        if (pass > 0 && pass < 1)
          Positioned(
            left: -150 + (width + 150) * pass,
            bottom: 4 + sink + sin(_time.value * 400).abs() * 2,
            child: Image.asset('assets/images/intro_scooter.png', width: 140),
          ),
        if (van > 0)
          Positioned(
            left: -160 + (width / 2 + 85) * van,
            bottom: 2 + sink,
            child: Image.asset('assets/images/splash_van.png', width: 150),
          ),
        if (wave > 0)
          Positioned(
            left: width / 2 - 75,
            bottom: -240 * (1 - wave),
            child: SizedBox(
              width: 150,
              height: 200,
              child: Stack(alignment: Alignment.bottomCenter, children: [
                Container(
                  width: 150,
                  height: 90,
                  decoration: BoxDecoration(
                    color: KivoColors.purple,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(75)),
                  ),
                ),
                Transform.rotate(
                  angle: sin(_time.value * 180) * .025,
                  alignment: Alignment.bottomCenter,
                  child: Image.asset('assets/images/intro_wave.png', height: 200),
                ),
              ]),
            ),
          ),
        if (words != null)
          Positioned(
            left: 14,
            top: 30,
            width: width / 2 - 75,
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

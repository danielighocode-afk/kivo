import 'dart:math';
import 'package:flutter/material.dart';
import 'theme.dart';

/// The short welcome over the map on "New delivery": the rider talks, then
/// a dome shows the pickup, the ride through the street and the drop-off. It plays every time and never takes a tap.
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
    for (final name in [
      'intro_wave.webp',
      'intro_pickup.webp',
      'intro_street.webp',
      'intro_ride.webp',
      'intro_dropoff.webp'
    ]) {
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
          height: 1.15,
          fontWeight: FontWeight.w800,
          color: Colors.white));

  /// A framed picture that springs up from the bottom and drops away again.
  Widget _photo(String name, double width, double from, double to) {
    final shown = _part(from, from + .6, Curves.easeOutBack) - _part(to - .4, to, Curves.easeIn);
    final w = min(width * .8, 300.0);
    if (shown <= 0) return const SizedBox();
    return Positioned(
      left: (width - w) / 2,
      width: w,
      bottom: 12 - 260 * (1 - shown),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 14)],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            // A slow zoom keeps the picture alive.
            child: Transform.scale(
              scale: 1 + .1 * _part(from, to),
              child: Image.asset('assets/images/$name', fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubble() {
    final t = _time.value * 18;
    if (t < 1.3 || t >= 6.9) return const SizedBox();
    final (String words, IconData icon) = t < 2.8
        ? ("Let's go!", Icons.two_wheeler_rounded)
        : t < 3.8
            ? ('Send a\npackage', Icons.inventory_2_rounded)
            : t < 4.8
                ? ('Or food?', Icons.fastfood_rounded)
                : ('Or both?', Icons.shopping_bag_rounded);
    final leave = _part(6.4, 6.9, Curves.easeIn);
    const dark = Color(0xFF1C1C1E);
    return Positioned(
      left: 12,
      top: 40 - 140 * leave,
      child: Opacity(
        opacity: 1 - leave,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(words),
          tween: Tween(begin: .3, end: 1),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, alignment: Alignment.bottomRight, child: child),
          child: SizedBox(
            width: 108,
            height: 108,
            child: Stack(children: [
              // The tail that points at the rider.
              Positioned(
                right: 10,
                bottom: 12,
                child: Transform.rotate(
                    angle: pi / 4, child: Container(width: 24, height: 24, color: dark)),
              ),
              Container(
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: dark, shape: BoxShape.circle),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, color: Colors.orange, size: 26),
                  const SizedBox(height: 4),
                  _title(words, 16),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _scene(double width) {
    final t = _time.value * 18;
    final wave = _part(0, .9, Curves.easeOutBack) - _part(7.9, 8.6, Curves.easeInBack);
    final dome = _part(7.9, 8.8, Curves.easeOutCubic) - _part(17.5, 18, Curves.easeInCubic);
    final grow = _part(16.3, 16.9, Curves.easeOutBack);
    final street = _part(11.2, 11.7, Curves.easeOutCubic) - _part(14.4, 14.8, Curves.easeIn);
    final ride = _part(11.4, 14.6, Curves.easeInOutSine);
    // Close up while riding, then out to show the whole street.
    final zoom = 1.8 - .8 * _part(13.2, 14.4, Curves.easeInOut);
    final panel = width * .94;
    final domeHeight = 150 + 90 * grow;
    final sink = -260 * (1 - dome);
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
                    top: Radius.elliptical(panel / 2, domeHeight * .85)),
              ),
            ),
          ),
        if (dome > 0 && t < 9.9)
          Positioned(
              left: 0,
              right: 0,
              bottom: 52 + sink,
              child: _title('INTRODUCING\nKIVO Delivery', 22)),
        if (grow > 0)
          Positioned(
              left: 0,
              right: 0,
              bottom: 110 + sink,
              child: Transform.scale(scale: grow, child: _title('Save time\n& money!', 30))),
        _photo('intro_pickup.webp', width, 9.4, 11.4),
        if (street > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: -180 * (1 - street),
            child: Transform.scale(
              scale: zoom,
              alignment: Alignment(-1 + 2 * ride, 1),
              child: Image.asset('assets/images/intro_street.webp', width: width),
            ),
          ),
        if (street > 0)
          Positioned(
            left: -150 + (width + 170) * ride,
            bottom: 2 - 180 * (1 - street) + sin(_time.value * 500).abs() * 2,
            child: Image.asset('assets/images/intro_ride.webp', width: 140),
          ),
        _photo('intro_dropoff.webp', width, 14.6, 16.5),
        if (wave > 0)
          Positioned(
            left: width / 2 - 62,
            bottom: -280 * (1 - wave) - 12,
            child: Transform.rotate(
              angle: sin(_time.value * 120) * .03,
              alignment: Alignment.bottomCenter,
              child: Image.asset('assets/images/intro_wave.webp', height: 250),
            ),
          ),
        _bubble(),
      ]),
    );
  }
}

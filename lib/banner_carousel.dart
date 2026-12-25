import 'dart:async';

import 'package:flutter/material.dart';

/// Home page banners: they slide by themselves and can also be swiped.
class BannerCarousel extends StatefulWidget {
  const BannerCarousel({super.key, required this.onFindRider});

  final VoidCallback onFindRider;

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  static const _texts = [
    'Deliver Without the Stress.',
    "You Grow Your Business.\nWe'll Move Your Deliveries.",
    'Every Delivery. Every Location.\nIn Real Time.',
    'The Right Rider Is Just a Tap Away.',
  ];

  // Starting far from zero lets people swipe both ways without reaching an end.
  final _pages = PageController(initialPage: 4000);
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _play();
  }

  void _play() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_pages.hasClients) {
        _pages.nextPage(duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            // Stay still while a finger is on the banner.
            child: Listener(
              onPointerDown: (_) => _timer?.cancel(),
              onPointerUp: (_) => _play(),
              onPointerCancel: (_) => _play(),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: PageView.builder(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _page = i % _texts.length),
                  itemBuilder: (context, i) => _banner(i % _texts.length),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _texts.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: const Color(0xFF8C5CCC).withValues(alpha: i == _page ? 1 : 0.25),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ],
      );

  Widget _banner(int i) => GestureDetector(
        onTap: i == 3 ? widget.onFindRider : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/banner_${i + 1}.jpg', fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xD9000000)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Text(
                _texts[i],
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      );
}

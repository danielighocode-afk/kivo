import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data.dart';
import '../motion.dart';
import '../theme.dart';
import '../widgets.dart';
import '../google.dart';
import 'auth.dart';
import 'home.dart';

Widget businessGate() =>
    const AccountGate(role: 'business', home: HomeShell(), welcome: WelcomeScreen());

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2800), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
            builder: (_) => db.auth.currentSession == null
                ? const WelcomeScreen()
                : businessGate()),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Color(0xFF1B0A45),
          body: _SplashScene(),
        ),
      );
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const _pages = [
    ('assets/images/welcome_store.png', 'Welcome to\nKIVO',
        'Manage deliveries, find riders and track in real-time.'),
    ('assets/images/welcome_track.png', 'Manage your\nriders',
        'Add your riders, assign deliveries and follow their progress.'),
    ('assets/images/welcome_delivery.png', 'Every delivery\nin one place',
        'See routes, statuses and history for each package.'),
  ];

  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(
            children: [
              const KivoLogo(),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) {
                    final (image, title, body) = _pages[i];
                    return Center(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            Appear(
                              child: Image.asset(image, width: 300, height: 300, fit: BoxFit.contain),
                            ),
                            const SizedBox(height: 32),
                            Text(title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 30, height: 1.2, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 12),
                            Text(body,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 16, color: KivoColors.muted)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? KivoColors.purple : KivoColors.lavender,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => last
                    ? _open(const RegisterScreen())
                    : _controller.nextPage(
                        duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                child: Text(last ? 'Get Started  →' : 'Next  →'),
              ),
              TextButton(
                onPressed: () => _open(const SignInScreen()),
                child: const Text('Sign In'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The city splash: the van and rider drive in and bounce, the drone floats.
class _SplashScene extends StatefulWidget {
  const _SplashScene();

  @override
  State<_SplashScene> createState() => _SplashSceneState();
}

class _SplashSceneState extends State<_SplashScene> with TickerProviderStateMixin {
  late final _enter =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  late final _idle =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _enter.dispose();
    _idle.dispose();
    super.dispose();
  }

  /// One picture on the 672 x 1470 scene. [from] is where it drives in from.
  Widget _moving(String name, double left, double top, double width,
          {required Offset from, required double bounce, double delay = 0, int speed = 1}) =>
      Positioned(
        left: left,
        top: top,
        width: width,
        child: AnimatedBuilder(
          animation: Listenable.merge([_enter, _idle]),
          builder: (context, child) {
            final away = 1 - Curves.easeOutCubic.transform(_enter.value);
            final up = sin(_idle.value * 2 * pi * speed + delay) * bounce;
            return Transform.translate(offset: from * away + Offset(0, up), child: child);
          },
          child: Image.asset('assets/images/splash_$name.png'),
        ),
      );

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: 672,
              height: 1470,
              child: Stack(
                children: [
                  Positioned.fill(
                      child: Image.asset('assets/images/splash_bg.jpg', fit: BoxFit.cover)),
                  _moving('drone', 335, 735, 175, from: const Offset(420, -90), bounce: 12),
                  _moving('van', 372, 1040, 255,
                      from: const Offset(360, 190), bounce: 3, delay: 2, speed: 3),
                  _moving('rider', 140, 1045, 225,
                      from: const Offset(-420, -40), bounce: 4, speed: 2),
                ],
              ),
            ),
          ),
          const Positioned(
            bottom: 32,
            left: 0,
            right: 0,
            child: Center(
              child: SizedBox(
                width: 140,
                child: LinearProgressIndicator(color: Colors.white, backgroundColor: Colors.white24),
              ),
            ),
          ),
        ],
      );
}

import 'dart:async';
import 'package:flutter/material.dart';
import '../data.dart';
import '../motion.dart';
import '../theme.dart';
import '../widgets.dart';
import 'auth.dart';
import 'home.dart';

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
    _timer = Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
            builder: (_) => db.auth.currentSession == null
                ? const WelcomeScreen()
                : const HomeShell()),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(gradient: KivoColors.heroGradient),
        child: const SafeArea(
          child: Column(
            children: [
              Spacer(flex: 2),
              KivoMark(size: 130, color: Colors.white),
              Text('KIVO',
                  style: TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w900)),
              SizedBox(height: 14),
              Text('Move. Deliver. Grow.',
                  style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
              SizedBox(height: 24),
              Text('Smart Delivery\nManagement for Businesses',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70)),
              Spacer(),
              _DriveIn(),
              Spacer(),
              SizedBox(
                width: 140,
                child: LinearProgressIndicator(color: Colors.white, backgroundColor: Colors.white24),
              ),
              SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const _pages = [
    ('assets/images/scooter.png', 'Welcome to\nKIVO',
        'Manage deliveries, find riders and track in real-time.'),
    ('assets/images/rider.png', 'Manage your\nriders',
        'Add your riders, assign deliveries and follow their progress.'),
    ('assets/images/box.png', 'Every delivery\nin one place',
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
                              child: Container(
                                width: 250,
                                height: 250,
                                padding: const EdgeInsets.all(20),
                                decoration: const BoxDecoration(
                                    color: KivoColors.lavender, shape: BoxShape.circle),
                                child: Image.asset(image),
                              ),
                            ),
                            const SizedBox(height: 32),
                            Text(title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 30, height: 1.2, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 12),
                            Text(body,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 16, color: KivoColors.muted)),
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

/// The scooter rides in from the left on the splash screen.
class _DriveIn extends StatelessWidget {
  const _DriveIn();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: -1, end: 0),
        duration: const Duration(milliseconds: 1400),
        curve: Curves.easeOutBack,
        builder: (context, x, child) =>
            Transform.translate(offset: Offset(x * 320, 0), child: child),
        child: Image.asset('assets/images/scooter.png', height: 190),
      );
}

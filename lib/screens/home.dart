import 'package:flutter/material.dart';
import '../banner_carousel.dart';
import '../data.dart';
import '../motion.dart';
import '../photo.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'business.dart';
import 'create_delivery.dart';
import 'deliveries.dart';
import 'riders.dart';
import 'verification.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  late Future<void> _loading = store.load();

  @override
  void initState() {
    super.initState();
    goHome.addListener(_showHome);
  }

  @override
  void dispose() {
    goHome.removeListener(_showHome);
    super.dispose();
  }

  void _showHome() => setState(() => _tab = 0);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _loading,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: SafeArea(child: Skeleton()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      EmptyState(errorText(snapshot.error!)),
                      TextButton(
                        onPressed: () => setState(() {
                          _loading = store.load();
                        }),
                        child: const Text('Try again'),
                      ),
                      TextButton(onPressed: () => signOut(context), child: const Text('Log out')),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        return _shell();
      },
    );
  }

  Widget _shell() {
    final page = switch (_tab) {
      1 => const AllDeliveriesScreen(),
      2 => const AnalyticsScreen(),
      3 => const ProfileScreen(),
      _ => _Dashboard(onProfile: () => setState(() => _tab = 3)),
    };
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero)
                .animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(key: ValueKey(_tab), child: page),
      ),
      bottomNavigationBar: _NavBar(
        selected: _tab,
        onSelect: (i) => setState(() => _tab = i),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  Widget _item(int index, IconData icon, String label) {
    final on = index == selected;
    final color = on ? Colors.white : Colors.white54;
    return Expanded(
      child: Pressable(
        onTap: () => onSelect(index),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              padding: EdgeInsets.symmetric(horizontal: on ? 16 : 6, vertical: 4),
              decoration: BoxDecoration(
                  color: on ? KivoColors.purple : Colors.transparent,
                  borderRadius: BorderRadius.circular(20)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: color, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
              color: KivoColors.dark ? KivoColors.card : KivoColors.navy,
              borderRadius: BorderRadius.circular(36)),
          child: Row(
            children: [
              _item(0, Icons.home_rounded, 'Home'),
              _item(1, Icons.inventory_2_rounded, 'Deliveries'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Pressable(
                  onTap: () => startDelivery(context),
                  child: Semantics(
                    label: 'Create delivery',
                    child: const CircleAvatar(
                      radius: 27,
                      backgroundColor: KivoColors.orange,
                      child: CircleAvatar(
                        radius: 23,
                        backgroundColor: Colors.white,
                        child: Icon(Icons.add_rounded, color: KivoColors.navy, size: 30),
                      ),
                    ),
                  ),
                ),
              ),
              _item(2, Icons.bar_chart_rounded, 'Analytics'),
              _item(3, Icons.person_rounded, 'Profile'),
            ],
          ),
        ),
      );
}

class _Dashboard extends StatefulWidget {
  const _Dashboard({required this.onProfile});

  final VoidCallback onProfile;

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  String _query = '';

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => RefreshIndicator(
            onRefresh: () async {
              try {
                await store.load();
              } catch (e) {
                if (context.mounted) toast(context, errorText(e));
              }
            },
            child: _content(context),
          ),
        ),
      );

  Widget _content(BuildContext context) {
    final business = store.business;
    final active = store.deliveries.where((d) => d.status.isActive).toList();
    final current = active.isEmpty ? null : active.first;
    final q = _query.trim().toLowerCase();
    final found = store.deliveries
        .where((d) => '${d.code} ${d.recipient}'.toLowerCase().contains(q))
        .take(q.isEmpty ? 5 : 20)
        .toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Appear(
          child: Row(
            children: [
              Pressable(
                onTap: widget.onProfile,
                child: const BusinessAvatar(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Pressable(
                  onTap: () => push<void>(context, const VerificationScreen()),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Hello, ${business?.name ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: KivoColors.muted)),
                      Text(business?.address ?? 'Add your business address',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: 'Notifications',
                style: IconButton.styleFrom(
                    backgroundColor: KivoColors.card, foregroundColor: KivoColors.text),
                icon: const Icon(Icons.notifications_none_rounded),
                onPressed: () => push<void>(context, const NotificationsScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Appear(
          order: 1,
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
                hintText: 'Search by ID or customer', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        const SizedBox(height: 16),
        if (q.isEmpty) ...[
          BannerCarousel(onFindRider: () => push<void>(context, const FindRiderScreen())),
          const SizedBox(height: 14),
          Appear(
            order: 2,
            child: Row(
              children: [
                Expanded(
                  child: _HeroCard(
                    title: 'New\nDelivery',
                    image: 'assets/images/scooter.png',
                    onTap: () => startDelivery(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _HeroCard(
                    title: 'My\nRiders',
                    image: 'assets/images/rider.png',
                    onTap: () => push<void>(context, const MyRidersScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Appear(
            order: 3,
            child: Column(
              children: [
                Row(children: [
                  _stat('Delivered', DeliveryStatus.delivered, 'delivered'),
                  const SizedBox(width: 12),
                  _stat('In Transit', DeliveryStatus.inTransit, 'transit'),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _stat('Pending', DeliveryStatus.pending, 'pending'),
                  const SizedBox(width: 12),
                  _stat('Delayed', DeliveryStatus.delayed, 'delayed'),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Appear(
            order: 4,
            child: KivoTile(
              icon: Icons.person_search_rounded,
              title: 'Find an independent rider',
              onTap: () => push<void>(context, const FindRiderScreen()),
            ),
          ),
          const SectionTitle('Current Delivery'),
          Appear(
            order: 5,
            child: current == null
                ? const EmptyState('No active deliveries yet.')
                : _CurrentCard(current),
          ),
          const SectionTitle('Recent Deliveries'),
        ],
        if (found.isEmpty && q.isNotEmpty) const EmptyState('No delivery matches your search.'),
        if (found.isEmpty && q.isEmpty)
          Text('Your deliveries will show here.',
              style: TextStyle(color: KivoColors.muted)),
        for (final (i, d) in found.indexed)
          Appear(key: ValueKey(d.id), order: i + 5, child: DeliveryTile(d)),
      ],
    );
  }

  Widget _stat(String label, DeliveryStatus status, String picture) => Expanded(
        child: Container(
          height: 132,
          decoration: BoxDecoration(
              color: KivoColors.card,
              borderRadius: BorderRadius.circular(24),
              boxShadow: softShadow),
          child: Stack(
            children: [
              Positioned(
                right: 4,
                bottom: 4,
                width: 100,
                height: 82,
                child: Image.asset('assets/images/stat_$picture.png',
                    fit: BoxFit.contain, alignment: Alignment.bottomRight),
              ),
              Positioned(
                left: 14,
                top: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    CountUp(store.count(status),
                        style: TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w800, color: status.color)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.title, required this.image, required this.onTap});

  final String title;
  final String image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          height: 156,
          decoration: BoxDecoration(
              color: KivoColors.card,
              borderRadius: BorderRadius.circular(24),
              boxShadow: softShadow),
          child: Stack(
            children: [
              Positioned(
                right: 4,
                bottom: 0,
                height: 112,
                child: Image.asset(image),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 16, height: 1.2, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      );
}

class _CurrentCard extends StatelessWidget {
  const _CurrentCard(this.delivery);

  final Delivery delivery;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => openDelivery(context, delivery),
        child: KivoCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(delivery.code,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        Text(delivery.recipient,
                            style: TextStyle(color: KivoColors.muted)),
                        Text(delivery.status.label,
                            style: TextStyle(
                                color: delivery.status.color, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  Image.asset('assets/images/box.png', height: 90),
                ],
              ),
              const SizedBox(height: 14),
              DeliveryProgress(delivery.status),
              const SizedBox(height: 10),
              Text('To: ${delivery.address}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: KivoColors.muted)),
            ],
          ),
        ),
      );
}

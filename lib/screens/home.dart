import 'package:flutter/material.dart';
import '../data.dart';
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
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _loading,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmptyState(Icons.cloud_off_rounded, errorText(snapshot.error!)),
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
          );
        }
        return _shell();
      },
    );
  }

  Widget _shell() {
    final page = switch (_tab) {
      1 => const AllDeliveriesScreen(),
      2 => const FindRiderScreen(),
      3 => const AnalyticsScreen(),
      4 => const ProfileScreen(),
      _ => const SafeArea(child: _Dashboard()),
    };
    return Scaffold(
      body: page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: Colors.white,
        indicatorColor: KivoColors.lavender,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.local_shipping_outlined), label: 'Deliveries'),
          NavigationDestination(
            icon: CircleAvatar(
              backgroundColor: KivoColors.purple,
              child: Icon(Icons.near_me_rounded, color: Colors.white),
            ),
            label: 'Find Rider',
          ),
          NavigationDestination(icon: Icon(Icons.bar_chart_rounded), label: 'Analytics'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), label: 'Profile'),
        ],
      ),
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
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
      );

  Widget _content(BuildContext context) {
    final business = store.business;
    final active = store.deliveries.where((d) => d.status.isActive).toList();
    final stats = [
      (Icons.local_shipping_rounded, DeliveryStatus.delivered, 'Delivered'),
      (Icons.send_rounded, DeliveryStatus.inTransit, 'In Transit'),
      (Icons.schedule_rounded, DeliveryStatus.pending, 'Pending'),
      (Icons.warning_rounded, DeliveryStatus.delayed, 'Delayed'),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          children: [
            const KivoLogo(size: 24),
            const Spacer(),
            IconButton(
              tooltip: 'Notifications',
              icon: const Icon(Icons.notifications_none_rounded),
              onPressed: () => push<void>(context, const NotificationsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text('Hello, ${business?.name ?? ''} 👋',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        if (business != null && business.address == null)
          KivoTile(
            icon: Icons.location_on_rounded,
            title: 'Add your business address',
            subtitle: 'Needed before your first delivery',
            onTap: () => push<void>(context, const VerificationScreen()),
          ),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: KivoColors.heroGradient,
            borderRadius: BorderRadius.circular(22),
            boxShadow: softShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Total Deliveries', style: TextStyle(color: Colors.white70)),
              Text('${store.deliveries.length}',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final (i, s) in stats.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              StatBox('${store.count(s.$2)}', s.$3, icon: s.$1, color: s.$2.color),
            ],
          ],
        ),
        const SectionTitle('Quick Actions'),
        KivoTile(
          icon: Icons.add_rounded,
          title: 'Create Delivery',
          onTap: () => startDelivery(context),
        ),
        KivoTile(
          icon: Icons.groups_rounded,
          title: 'Manage My Riders',
          onTap: () => push<void>(context, const MyRidersScreen()),
        ),
        KivoTile(
          icon: Icons.search_rounded,
          title: 'Find a Rider (On-Demand)',
          onTap: () => push<void>(context, const FindRiderScreen()),
        ),
        const SectionTitle('Active Deliveries'),
        if (active.isEmpty)
          const EmptyState(Icons.local_shipping_outlined, 'No active deliveries yet.'),
        for (final d in active) DeliveryTile(d),
      ],
    );
  }
}

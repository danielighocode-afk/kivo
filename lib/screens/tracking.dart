import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data.dart';
import '../maps.dart';
import '../motion.dart';
import '../shared.dart';
import '../theme.dart';
import 'business.dart';
import 'create_delivery.dart';
import 'deliveries.dart';

/// Map on top, dark delivery panel below.
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.deliveryId});

  final String deliveryId;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  Future<RouteInfo?>? _route;

  @override
  void initState() {
    super.initState();
    final d = store.deliveryById(widget.deliveryId);
    if (d != null) _route = findRoute(d.pickup, d.address);
  }

  Widget _mapArea(AsyncSnapshot<RouteInfo?> snapshot) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    final route = snapshot.data;
    if (route != null) return RouteMap(route);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          snapshot.hasError
              ? 'The map could not load. Check your internet connection.'
              : 'We could not find one of these addresses on the map.\n'
                  'Add the street, area and city.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: KivoColors.muted),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<RouteInfo?>(
        future: _route,
        builder: (context, snapshot) => Column(
          children: [
            Expanded(
              flex: 4,
              child: Stack(
                children: [
                  Positioned.fill(
                      child: ColoredBox(color: KivoColors.lavender, child: _mapArea(snapshot))),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const _RoundBack(),
                          const Spacer(),
                          if (snapshot.data != null)
                            Appear(
                              child: Chip(
                                backgroundColor: Colors.white,
                                label: Text(
                                    '${snapshot.data!.km.toStringAsFixed(1)} km · '
                                    '~${snapshot.data!.minutes} min drive'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 5,
              child: ListenableBuilder(
                listenable: store,
                builder: (context, _) => _panel(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final d = store.deliveryById(widget.deliveryId);
    if (d == null) return const SizedBox.shrink();
    final rider = store.riderById(d.riderId);
    return Container(
      decoration: const BoxDecoration(
        color: KivoColors.navy,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(d.code,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              ),
              Chip(
                backgroundColor: d.status.color,
                side: BorderSide.none,
                label: Text(d.status.label, style: const TextStyle(color: Colors.white)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          DeliveryProgress(d.status, dark: true),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fact('From', d.pickup),
              const SizedBox(width: 16),
              _fact('To', d.address),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fact('Customer', '${d.recipient}\n${d.phone}'),
              const SizedBox(width: 16),
              _fact('Created', '${shortDate(d.createdAt)}\n${d.preference}'),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.white10, borderRadius: BorderRadius.circular(22)),
            child: Row(
              children: [
                Avatar(rider?.name ?? '?'),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(rider?.name ?? 'No rider yet',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
                if (rider != null) ...[
                  IconButton.filled(
                    tooltip: 'Call rider',
                    onPressed: () => callNumber(context, rider.phone),
                    icon: const Icon(Icons.call_rounded),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: 'Text rider',
                    style: IconButton.styleFrom(
                        backgroundColor: Colors.white, foregroundColor: KivoColors.navy),
                    onPressed: () => launchUrl(
                        Uri(scheme: 'sms', path: rider.phone.replaceAll(' ', ''))),
                    icon: const Icon(Icons.chat_bubble_rounded),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (d.status == DeliveryStatus.pending && rider == null)
            FilledButton(
                onPressed: () => chooseRider(context, d), child: const Text('Assign a Rider')),
          if (d.status == DeliveryStatus.pending && rider != null) ...[
            BusyButton(
                key: const ValueKey('pickup'),
                label: 'Mark as Picked Up',
                onPressed: () => store.setStatus(d, DeliveryStatus.inTransit)),
            TextButton(
              onPressed: () => chooseRider(context, d),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Change rider'),
            ),
          ],
          if (d.status == DeliveryStatus.inTransit || d.status == DeliveryStatus.delayed)
            BusyButton(
                key: const ValueKey('delivered'),
                label: 'Mark as Delivered',
                onPressed: () => store.setStatus(d, DeliveryStatus.delivered)),
          TextButton(
            onPressed: () => push<void>(context, DisputeScreen(deliveryId: d.id)),
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            child: const Text('Report a problem'),
          ),
          if (d.status == DeliveryStatus.pending)
            TextButton(
              onPressed: () async {
                try {
                  await store.setStatus(d, DeliveryStatus.cancelled);
                } catch (e) {
                  if (context.mounted) toast(context, errorText(e));
                }
              },
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF8A8A)),
              child: const Text('Cancel delivery'),
            ),
        ],
      ),
    );
  }

  Widget _fact(String label, String value) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 13)),
          ],
        ),
      );
}

class _RoundBack extends StatelessWidget {
  const _RoundBack();

  @override
  Widget build(BuildContext context) => IconButton.filled(
        tooltip: 'Back',
        style: IconButton.styleFrom(
            backgroundColor: Colors.white, foregroundColor: KivoColors.navy),
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.arrow_back_rounded),
      );
}

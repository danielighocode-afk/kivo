import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data.dart';
import '../shared.dart';
import '../theme.dart';
import 'business.dart';
import 'create_delivery.dart';

/// Opens the phone's dialler with the number filled in.
Future<void> callNumber(BuildContext context, String phone) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));
  if (!ok && context.mounted) toast(context, 'Could not open the phone app');
}

class DeliveryTile extends StatelessWidget {
  const DeliveryTile(this.delivery, {super.key});

  final Delivery delivery;

  @override
  Widget build(BuildContext context) => KivoTile(
        leading: Avatar(delivery.recipient),
        title: '${delivery.code} · ${delivery.recipient}',
        subtitle: delivery.status.label,
        subtitleColor: delivery.status.color,
        onTap: () => push<void>(context, DeliveryDetailsScreen(deliveryId: delivery.id)),
      );
}

class AllDeliveriesScreen extends StatefulWidget {
  const AllDeliveriesScreen({super.key});

  @override
  State<AllDeliveriesScreen> createState() => _AllDeliveriesScreenState();
}

class _AllDeliveriesScreenState extends State<AllDeliveriesScreen> {
  String _filter = 'All';
  String _query = '';

  bool _matches(Delivery d) {
    final inFilter = switch (_filter) {
      'Active' => d.status.isActive,
      'Completed' => d.status == DeliveryStatus.delivered,
      'Cancelled' => d.status == DeliveryStatus.cancelled,
      _ => true,
    };
    return inFilter &&
        '${d.code} ${d.recipient}'.toLowerCase().contains(_query.toLowerCase());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = store.deliveries.where(_matches).toList();
          return KivoPage(
            title: 'All Deliveries',
            actions: [
              IconButton(
                tooltip: 'Create delivery',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => startDelivery(context),
              ),
            ],
            children: [
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                    hintText: 'Search deliveries...', prefixIcon: Icon(Icons.search_rounded)),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ['All', 'Active', 'Completed', 'Cancelled'])
                    ChoiceChip(
                      label: Text(f),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (list.isEmpty)
                const EmptyState(Icons.local_shipping_outlined, 'No deliveries here yet.'),
              for (final d in list) DeliveryTile(d),
            ],
          );
        },
      );
}

class DeliveryDetailsScreen extends StatelessWidget {
  const DeliveryDetailsScreen({super.key, required this.deliveryId});

  final String deliveryId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final d = store.deliveryById(deliveryId);
          if (d == null) {
            return const KivoPage(title: 'Delivery', children: [
              EmptyState(Icons.search_off_rounded, 'Delivery not found.'),
            ]);
          }
          final rider = store.riderById(d.riderId);
          return KivoPage(
            title: d.code,
            children: [
              KivoTile(
                  icon: Icons.local_shipping_rounded,
                  title: d.status.label,
                  subtitle: '${d.preference} · ${shortDate(d.createdAt)}',
                  subtitleColor: d.status.color),
              KivoTile(icon: Icons.storefront_rounded, title: 'Pickup', subtitle: d.pickup),
              KivoTile(
                icon: Icons.person_rounded,
                title: '${d.recipient} · ${d.phone}',
                subtitle: d.address,
                trailing: IconButton(
                  tooltip: 'Call recipient',
                  icon: const Icon(Icons.call_outlined),
                  onPressed: () => callNumber(context, d.phone),
                ),
              ),
              KivoTile(
                icon: Icons.delivery_dining_rounded,
                title: rider?.name ?? 'No rider yet',
                subtitle: rider?.phone,
                trailing: rider == null
                    ? null
                    : IconButton(
                        tooltip: 'Call rider',
                        icon: const Icon(Icons.call_outlined),
                        onPressed: () => callNumber(context, rider.phone),
                      ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                    'Live tracking and tracking links arrive with the KIVO Rider app. '
                    'For now, update the status here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: KivoColors.muted, fontSize: 13)),
              ),
              if (d.status == DeliveryStatus.pending && rider == null)
                FilledButton(
                    onPressed: () => chooseRider(context, d), child: const Text('Assign a Rider')),
              if (d.status == DeliveryStatus.pending && rider != null) ...[
                BusyButton(
                    key: const ValueKey('pickup'),
                    label: 'Mark as Picked Up',
                    onPressed: () => store.setStatus(d, DeliveryStatus.inTransit)),
                TextButton(
                    onPressed: () => chooseRider(context, d), child: const Text('Change rider')),
              ],
              if (d.status == DeliveryStatus.inTransit || d.status == DeliveryStatus.delayed)
                BusyButton(
                    key: const ValueKey('delivered'),
                    label: 'Mark as Delivered',
                    onPressed: () => store.setStatus(d, DeliveryStatus.delivered)),
              TextButton(
                  onPressed: () => push<void>(context, DisputeScreen(deliveryId: d.id)),
                  child: const Text('Report a problem')),
              if (d.status == DeliveryStatus.pending)
                TextButton(
                  onPressed: () async {
                    try {
                      await store.setStatus(d, DeliveryStatus.cancelled);
                    } catch (e) {
                      if (context.mounted) toast(context, errorText(e));
                    }
                  },
                  style: TextButton.styleFrom(foregroundColor: KivoColors.red),
                  child: const Text('Cancel delivery'),
                ),
            ],
          );
        },
      );
}

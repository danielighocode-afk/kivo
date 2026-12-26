import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../data.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';
import 'route.dart';

/// First step of a new delivery: a "Delivering to?" box and the last three
/// places this business has delivered to.
class NewDeliveryScreen extends StatelessWidget {
  const NewDeliveryScreen({super.key});

  List<Suggestion> get _recent {
    final seen = <String>{};
    final from = store.business?.point;
    return [
      // Deliveries are held newest first.
      for (final d in store.deliveries)
        if (d.status == DeliveryStatus.delivered && seen.add(d.address.trim().toLowerCase()))
          Suggestion(d.address, '',
              point: d.dropoffPoint,
              km: from == null || d.dropoffPoint == null
                  ? null
                  : const Distance().as(LengthUnit.Meter, from, d.dropoffPoint!) / 1000),
    ].take(3).toList();
  }

  void _open(BuildContext context, [Suggestion? dropoff]) =>
      push<void>(context, RouteScreen(dropoff: dropoff));

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              const Align(alignment: Alignment.centerLeft, child: RoundBackButton()),
              const SizedBox(height: 8),
              const Text('New delivery',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Material(
                color: KivoColors.lavender,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _open(context),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(children: [
                      Icon(Icons.search_rounded, color: KivoColors.text),
                      const SizedBox(width: 14),
                      const Text('Delivering to?',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final s in _recent)
                PlaceRow(
                    icon: Icons.schedule_rounded, place: s, onTap: () => _open(context, s)),
            ],
          ),
        ),
      );
}

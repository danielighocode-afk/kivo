import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../data.dart';
import '../intro.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';
import 'route.dart';

/// First step of a new delivery: a "Delivering to?" box and the last three
/// places this business has delivered to.
class NewDeliveryScreen extends StatefulWidget {
  const NewDeliveryScreen({super.key});

  @override
  State<NewDeliveryScreen> createState() => _NewDeliveryScreenState();
}

class _NewDeliveryScreenState extends State<NewDeliveryScreen> {
  static const _maxLift = 140.0;

  /// How far the card has been dragged up.
  double _lift = 0;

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
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(clipBehavior: Clip.none, children: [
              // The map runs under the card, so the rounded corners show.
              Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: -28,
                  child: LiveMap(centre: store.business?.point, bottomPadding: 28)),
              const Positioned(left: 0, right: 0, bottom: 0, child: DeliveryIntro()),
              const SafeArea(
                  child: Padding(padding: EdgeInsets.all(12), child: RoundBackButton())),
            ]),
          ),
          GestureDetector(
            onVerticalDragUpdate: (d) =>
                setState(() => _lift = (_lift - d.delta.dy).clamp(0.0, _maxLift)),
            onVerticalDragEnd: (_) =>
                setState(() => _lift = _lift > _maxLift / 2 ? _maxLift : 0),
            child: Material(
              color: KivoColors.card,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                              color: Colors.grey.shade400,
                              borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                      const Text('New delivery',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Material(
                        color: KivoColors.lavender,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _open(context),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(children: [
                              Icon(Icons.search_rounded, color: KivoColors.text),
                              const SizedBox(width: 14),
                              const Text('Where are we delivering to?',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            ]),
                          ),
                        ),
                      ),
                      for (final s in _recent)
                        PlaceRow(
                            icon: Icons.schedule_rounded,
                            place: s,
                            onTap: () => _open(context, s)),
                      // Grows as the card is dragged up.
                      AnimatedContainer(
                          duration: const Duration(milliseconds: 120), height: _lift),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
}

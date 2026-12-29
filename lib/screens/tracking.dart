import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import '../chat.dart';
import '../data.dart';
import 'offers.dart';
import '../rating.dart';
import '../maps.dart';
import '../receipt.dart';
import '../rider_picture.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'business.dart';
import 'create_delivery.dart';
import 'deliveries.dart';
import 'picker.dart';

/// Full-screen map with a panel you can swipe up and down.
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.deliveryId});

  final String deliveryId;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  static const _openSize = 0.46;
  RouteInfo? _route;
  RiderSpot? _spot;
  RouteInfo? _riderRoute;
  LatLng? _routedFrom, _routedTo;
  RiderCard? _card;
  String? _cardFor;
  Timer? _timer;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    _loadRoute();
    _loadCard();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Picks up the rider's progress and position.
  Future<void> _poll() async {
    final d = store.deliveryById(widget.deliveryId);
    if (_polling || d == null || !d.status.isActive) return;
    _polling = true;
    try {
      await store.refresh(d.id);
      await _loadCard();
      final spot = await store.riderLocation(d.id);
      if (!mounted) return;
      setState(() => _spot = spot);
      await _routeRider();
    } catch (_) {
      // Keep what is on screen; the next tick tries again.
    } finally {
      _polling = false;
    }
  }

  /// The assigned rider's picture and vehicle, fetched when the rider changes.
  Future<void> _loadCard() async {
    final id = store.deliveryById(widget.deliveryId)?.riderId;
    if (id == _cardFor) return;
    try {
      final card = id == null ? null : await store.riderCard(id);
      if (!mounted) return;
      _cardFor = id;
      setState(() => _card = card);
    } catch (_) {
      // The initial shows instead; tried again on the next poll.
    }
  }

  /// The road from the rider to their next stop, with distance and time.
  Future<void> _routeRider() async {
    final d = store.deliveryById(widget.deliveryId);
    final here = _spot?.point;
    final toCustomer = d?.riderStage == 'picked_up' || d?.riderStage == 'at_customer';
    final end = toCustomer ? d?.dropoffPoint : d?.pickupPoint;
    if (here == null || end == null || d == null || !d.status.isActive) {
      if (_riderRoute != null) setState(() => _riderRoute = null);
      _routedFrom = null;
      return;
    }
    // Ask again only when the next stop changes or the rider has moved.
    if (_routedFrom != null &&
        _routedTo == end &&
        const Distance().as(LengthUnit.Meter, _routedFrom!, here) < 80) {
      return;
    }
    final route = await findRoute(here, end);
    if (!mounted) return;
    _routedFrom = here;
    _routedTo = end;
    setState(() => _riderRoute = route);
  }

  Future<void> _loadRoute() async {
    final d = store.deliveryById(widget.deliveryId);
    final from = d?.pickupPoint, to = d?.dropoffPoint;
    if (from == null || to == null) return;
    try {
      final route = await findRoute(from, to);
      if (mounted) setState(() => _route = route);
    } catch (_) {
      if (mounted) toast(context, 'The route could not load. Check your internet.');
    }
  }

  Future<void> _setFee(Delivery d) async {
    var typed = d.fee > 0 ? '${d.fee}' : '';
    final fee = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delivery price (₦)'),
        content: TextFormField(
          initialValue: typed,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(7),
          ],
          onChanged: (v) => typed = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, int.tryParse(typed)), child: const Text('Save')),
        ],
      ),
    );
    if (fee == null || fee <= 0 || !mounted) return;
    try {
      await store.setFee(d, fee);
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    }
  }

  Future<void> _setPoints(Delivery d) async {
    final from = await pickLocation(context,
        title: 'Where is the pickup?',
        start: d.pickupPoint ?? store.business?.point,
        query: d.pickup);
    if (from == null || !mounted) return;
    final to = await pickLocation(context,
        title: 'Where is the drop-off?',
        start: d.dropoffPoint ?? from,
        query: d.address);
    if (to == null || !mounted) return;
    try {
      await store.setPoints(d, from, to);
      await _loadRoute();
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    }
  }

  /// Takes the place of the map once the delivery is done.
  Widget _receipt(Delivery d) => ReceiptScreen(
        Receipt(
          code: d.code,
          deliveredAt: d.deliveredAt,
          business: store.business?.name ?? '',
          rider: store.riderById(d.riderId)?.name ?? 'Not recorded',
          customer: d.recipient,
          pickup: d.pickup,
          dropoff: d.address,
          price: naira(d.fee),
        ),
        extra: d.riderStage == 'completed' && store.riderById(d.riderId)?.userId != null
            ? RateRider(d.id)
            : null,
        onHome: () => goHome.value++,
        onReport: () => push<void>(context, DisputeScreen(deliveryId: d.id)),
      );

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return Scaffold(
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final d = store.deliveryById(widget.deliveryId);
          if (d == null) return const Center(child: Text('Delivery not found'));
          if (d.status == DeliveryStatus.delivered) return _receipt(d);
          return Stack(
            children: [
              LiveMap(
                pickup: d.pickupPoint,
                dropoff: d.dropoffPoint,
                route: _route,
                riderRoute: _riderRoute,
                riders: [
                  if (_spot != null && d.status.isActive) MapRider(_spot!.point),
                ],
                centre: d.pickupPoint ?? store.business?.point,
                bottomPadding: height * _openSize,
              ),
              const SafeArea(
                child: Padding(padding: EdgeInsets.all(12), child: RoundBackButton()),
              ),
              DraggableScrollableSheet(
                initialChildSize: _openSize,
                minChildSize: 0.18,
                maxChildSize: 0.9,
                snap: true,
                snapSizes: const [_openSize],
                builder: (context, scroll) => _panel(context, d, scroll),
              ),
            ],
          );
        },
      ),
    );
  }

  String _seen(DateTime at) {
    final minutes = DateTime.now().difference(at).inMinutes;
    return minutes < 1 ? 'Live location: just now' : 'Last location: $minutes min ago';
  }

  Widget _panel(BuildContext context, Delivery d, ScrollController scroll) {
    final rider = store.riderById(d.riderId);
    final route = _route;
    final otp = store.otps[d.id];
    final usesApp = rider?.usesApp ?? false;
    final card = _cardFor == d.riderId ? _card : null;
    // An independent's number is shared only after they accept.
    final canCall = rider != null && (rider.employed || d.riderStage != null);
    final heading = d.riderStage == 'accepted' && d.status.isActive && _riderRoute != null
        ? 'Pickup in ${_riderRoute!.minutes} min'
        : d.code;
    // With KIVO Rider the customer's code finishes the job, unless the rider is stuck.
    final manual = !usesApp || d.riderStage == 'failed' || (otp?.locked ?? false);
    final stage = switch (d.riderStage) {
      'accepted' => 'Rider accepted and is heading to pickup',
      'at_pickup' => 'Rider is at the pickup',
      'picked_up' => 'Rider picked up the package',
      'at_customer' => 'Rider is with the customer',
      'completed' => 'Confirmed with the customer\'s code',
      'failed' => 'Rider could not deliver: ${d.failReason ?? 'no reason given'}',
      _ => usesApp && d.status == DeliveryStatus.pending
          ? 'Waiting for the rider to accept'
          : null,
    };
    return Container(
      decoration: BoxDecoration(
        color: KivoColors.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 20)],
      ),
      child: ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          Center(
            child: Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                  color: KivoColors.line, borderRadius: BorderRadius.circular(3)),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(heading,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    Text(
                        route == null
                            ? d.status.label
                            : '${d.status.label} · ${route.km.toStringAsFixed(1)} km · '
                                '~${route.minutes} min drive',
                        style: TextStyle(color: d.status.color, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              Image.asset('assets/images/box.png', height: 56),
            ],
          ),
          if (d.pickupPoint == null || d.dropoffPoint == null) ...[
            const SizedBox(height: 12),
            KivoTile(
              icon: Icons.add_location_alt_rounded,
              title: 'Set the locations on the map',
              subtitle: 'Needed to show the route',
              onTap: () => _setPoints(d),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: KivoColors.lavender, borderRadius: BorderRadius.circular(20)),
            child: Row(
              children: [
                card == null ? Avatar(rider?.name ?? '?') : RiderPicture(card),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rider?.name ?? 'No rider yet',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (card != null)
                        Text(card.vehicle,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      if (stage != null)
                        Text(stage,
                            style: TextStyle(fontSize: 12, color: KivoColors.muted)),
                      if (_riderRoute != null && d.status.isActive)
                        Text(
                            '${_riderRoute!.km.toStringAsFixed(1)} km · '
                            '~${_riderRoute!.minutes} min from '
                            '${d.riderStage == 'picked_up' || d.riderStage == 'at_customer' ? 'customer' : 'pickup'}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (_spot != null && d.status.isActive)
                        Text(_seen(_spot!.updatedAt!),
                            style: TextStyle(fontSize: 12, color: KivoColors.muted)),
                    ],
                  ),
                ),
                if (canCall) ...[
                  IconButton.filled(
                    tooltip: 'Call rider',
                    onPressed: () => callNumber(context, rider.phone),
                    icon: const Icon(Icons.call_rounded),
                  ),
                  Column(children: [
                    IconButton.filledTonal(
                      tooltip: 'Message rider',
                      onPressed: () => push<void>(
                          context,
                          ChatScreen(
                            deliveryId: d.id,
                            quickReplies: const [
                              'Where are you now?',
                              'The package is ready',
                              'Please call me',
                              'Thank you',
                            ],
                            package: Image.asset('assets/images/box.png'),
                            background: KivoColors.lavender,
                            card: KivoColors.card,
                            ink: KivoColors.text,
                            muted: KivoColors.muted,
                          )),
                      icon: const Icon(Icons.chat_bubble_rounded),
                    ),
                    UnreadBadge(d.id),
                  ]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (otp != null && d.status.isActive) ...[
            KivoTile(
              icon: Icons.lock_rounded,
              title: 'Delivery code: ${otp.code}',
              subtitle: otp.locked
                  ? 'Locked after 5 wrong tries'
                  : 'Give it only to the customer',
              trailing: IconButton(
                tooltip: 'Text the code to the customer',
                icon: const Icon(Icons.sms_rounded),
                onPressed: () => sendText(
                    context,
                    d.phone,
                    '${store.business?.name ?? 'KIVO'}: your delivery ${d.code} code is '
                        '${otp.code}. Give it to the rider only when you receive your package.'),
              ),
            ),
          ],
          if (d.status == DeliveryStatus.pending && rider == null)
            KivoCard(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SwitchListTile(
                title: const Text('Open to independent riders'),
                value: d.openToAll,
                onChanged: (v) async {
                  try {
                    await store.setOpen(d, v);
                  } catch (e) {
                    if (context.mounted) toast(context, errorText(e));
                  }
                },
              ),
            ),
          if (d.status == DeliveryStatus.pending && rider == null)
            FilledButton(
                onPressed: () => chooseRider(context, d), child: const Text('Assign a Rider')),
          if (d.status == DeliveryStatus.pending && rider == null)
            OutlinedButton(
                onPressed: () => push<void>(context, OfferScreen(d)),
                child: const Text('Offer a price to riders')),
          if (d.status == DeliveryStatus.pending && rider != null) ...[
            if (!usesApp)
              BusyButton(
                  key: const ValueKey('pickup'),
                  label: 'Mark as Picked Up',
                  onPressed: () => store.setStatus(d, DeliveryStatus.inTransit)),
            TextButton(
                onPressed: () => chooseRider(context, d), child: const Text('Change rider')),
          ],
          if (d.riderStage == 'failed' && d.status == DeliveryStatus.delayed)
            TextButton(
              onPressed: () async {
                try {
                  await store.reassign(d);
                } catch (e) {
                  if (context.mounted) toast(context, errorText(e));
                }
              },
              child: const Text('Give it to another rider'),
            ),
          if (manual &&
              (d.status == DeliveryStatus.inTransit || d.status == DeliveryStatus.delayed))
            BusyButton(
                key: const ValueKey('delivered'),
                label: 'Mark as Delivered',
                onPressed: () => store.setStatus(d, DeliveryStatus.delivered)),
          const SizedBox(height: 18),
          DeliveryProgress(d.status),
          const SizedBox(height: 18),
          KivoTile(icon: Icons.storefront_rounded, title: 'From', subtitle: d.pickup),
          KivoTile(icon: Icons.home_rounded, title: 'To', subtitle: d.address),
          KivoTile(
            icon: Icons.payments_rounded,
            title: 'Delivery price: ${naira(d.fee)}',
            subtitle: d.status == DeliveryStatus.pending ? 'Tap to change' : null,
            onTap: d.status == DeliveryStatus.pending ? () => _setFee(d) : null,
          ),
          KivoTile(
            icon: Icons.person_rounded,
            title: '${d.recipient} · ${d.phone}',
            subtitle: '${shortDate(d.createdAt)} · ${d.preference}',
            trailing: IconButton(
              tooltip: 'Call customer',
              icon: const Icon(Icons.call_outlined),
              onPressed: () => callNumber(context, d.phone),
            ),
          ),
          if (d.pickupPoint != null && d.dropoffPoint != null)
            TextButton(
                onPressed: () => _setPoints(d), child: const Text('Change map locations')),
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
      ),
    );
  }
}

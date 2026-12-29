import 'dart:async';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../data.dart';
import '../rider_picture.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'tracking.dart';

/// One card for a whole booking: who receives it, the price, then the riders.
class OfferScreen extends StatefulWidget {
  const OfferScreen(Delivery this.delivery, {super.key})
      : from = null,
        to = null,
        pickup = null,
        address = null;
  const OfferScreen.book(
      {super.key, required this.from, required this.to, required this.pickup, required this.address})
      : delivery = null;

  final Delivery? delivery;
  final LatLng? from, to;
  final String? pickup, address;

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  late Delivery? _delivery = widget.delivery;
  late int _price = widget.delivery?.fee ?? 2000;
  bool _auto = false, _searching = false, _busy = false;
  List<MapRider> _riders = [];
  LatLng? get _from => _delivery?.pickupPoint ?? widget.from;
  LatLng? get _to => _delivery?.dropoffPoint ?? widget.to;
  List<Map<String, dynamic>> _offers = [];
  final _seen = <String>{}; // offers already shown as a pop-up
  bool _popup = false;
  RouteInfo? _route;
  Timer? _timer;
  String get _id => _delivery!.id;

  @override
  void initState() {
    super.initState();
    _loadRoute();
    _loadExtras();
  }

  /// Online riders on the map, and the starting price for a new booking.
  Future<void> _loadExtras() async {
    try {
      final cards = await store.independentRiders();
      final base = widget.delivery == null ? await db.rpc('base_price') as int : null;
      if (!mounted) return;
      setState(() {
        _riders = [for (final r in cards) if (r.point != null) MapRider(r.point!)];
        _price = base ?? _price;
      });
    } catch (_) {}
  }

  Future<void> _loadRoute() async {
    final a = _from, b = _to;
    if (a == null || b == null) return;
    try {
      final road = await findRoute(a, b);
      if (mounted) setState(() => _route = road);
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) toast(context, 'That did not work. Try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _poll() async {
    if (_popup) return;
    try {
      final rows = await db.rpc('offers_for', params: {'p_delivery': _id}) as List;
      await store.refresh(_id);
      if (!mounted) return;
      // Auto-accept may already have given the delivery to a rider.
      if (store.deliveries.any((d) => d.id == _id && d.riderStage != null)) {
        _timer?.cancel();
        await _picked();
        return;
      }
      setState(() => _offers = List<Map<String, dynamic>>.from(rows));
      if (_popup || ModalRoute.of(context)?.isCurrent != true) return;
      for (final o in _offers) {
        if (_seen.add('${o['user_id']}:${o['price']}')) {
          _showOffer(o);
          break;
        }
      }
    } catch (_) {}
  }

  Future<void> _find() async {
    if (_delivery == null && !_form.currentState!.validate()) return;
    await _run(() async {
      _delivery ??= await store.create(
        from: widget.from!,
        to: widget.to!,
        recipient: _name.text.trim(),
        phone: _phone.text.trim(),
        pickup: widget.pickup!,
        address: widget.address!,
        preference: 'Fastest Delivery',
        openToAll: false,
        fee: _price,
      );
      await db.rpc('ask_price', params: {'p_delivery': _id, 'p_price': _price, 'p_auto': _auto});
      _seen.clear();
      setState(() => _searching = true);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
    });
  }

  void _track() => Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => TrackingScreen(deliveryId: _id)),
      (route) => route.isFirst);

  Future<void> _picked() async {
    final details = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/images/order_picked.png', height: 190),
            const SizedBox(height: 18),
            const Text('Your order has been picked',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text('Your rider is getting ready for pickup.',
                style: TextStyle(color: KivoColors.muted)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delivery details')),
            ),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Back to Home')),
            ),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    details == false ? Navigator.of(context).popUntil((r) => r.isFirst) : _track();
  }

  Future<void> _answer(String function, Map<String, dynamic> o) => _run(() async {
        await db.rpc(function, params: {'p_delivery': _id, 'p_user': o['user_id']});
        await _poll();
      });

  RiderCard _rider(Map<String, dynamic> o) => RiderCard.fromRow({
        ...o,
        'vehicle_type': o['vehicle'],
        'verified': true,
        'own': false,
        'completed': o['completed'] ?? 0,
      });

  /// Pops up when a rider sends a price.
  Future<void> _showOffer(Map<String, dynamic> o) async {
    _popup = true;
    final rider = _rider(o);
    final rated = (o['total'] as int) > 0;
    final accept = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        alignment: Alignment.topCenter,
        insetPadding: const EdgeInsets.fromLTRB(16, 60, 16, 16),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(naira(o['price'] as int),
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              RiderPicture(rider, radius: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                      rated
                          ? '${rider.name}  ★ ${(o['average'] as num).toStringAsFixed(1)}'
                          : rider.name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  Text('${rider.completed} deliveries',
                      style: TextStyle(color: KivoColors.muted)),
                  Text(rider.vehicle, style: TextStyle(color: KivoColors.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: FilledButton.tonal(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Decline'))),
              const SizedBox(width: 10),
              Expanded(
                  child: FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Accept'))),
            ]),
          ]),
        ),
      ),
    );
    _popup = false;
    if (!mounted || accept == null) return;
    await _answer(accept ? 'accept_offer' : 'decline_offer', o);
  }

  Widget _round(IconData icon, int change) => IconButton.filledTonal(
      tooltip: change < 0 ? 'Lower price' : 'Raise price',
      onPressed: _searching || _price + change < 100 ? null : () => setState(() => _price += change),
      icon: Icon(icon, color: KivoColors.text));

  Widget _offer(Map<String, dynamic> o) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: KivoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              RiderPicture(_rider(o)),
              const SizedBox(width: 12),
              Text(naira(o['price'] as int),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            ]),
            Text([
              o['name'],
              if ((o['total'] as int) > 0)
                '★ ${(o['average'] as num).toStringAsFixed(1)} (${o['total']})',
              o['vehicle'],
            ].whereType<String>().join('  ·  ')),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                    onPressed: _busy ? null : () => _answer('decline_offer', o),
                    child: const Text('Decline')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                    onPressed: _busy ? null : () => _answer('accept_offer', o),
                    child: const Text('Accept')),
              ),
            ]),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    Widget place(IconData icon, String text) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: KivoColors.text),
        title: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis));
    Widget field(TextEditingController c, String hint, [TextInputType? type]) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextFormField(
              controller: c,
              keyboardType: type,
              enabled: _delivery == null,
              validator: (v) => (v ?? '').trim().isEmpty ? 'This field is required' : null,
              decoration: InputDecoration(hintText: hint)),
        );
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: LiveMap(
              pickup: _from,
              dropoff: _to,
              route: _route,
              riders: _riders,
              bottomPadding: MediaQuery.sizeOf(context).height * 0.55),
        ),
        const SafeArea(child: Padding(padding: EdgeInsets.all(12), child: RoundBackButton())),
        DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.3,
          maxChildSize: 0.92,
          builder: (context, scroll) => Material(
            color: KivoColors.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(
                      child: Container(width: 44, height: 5,
                          decoration: BoxDecoration(
                              color: KivoColors.line, borderRadius: BorderRadius.circular(3)))),
                  place(Icons.radio_button_checked_rounded, _delivery?.pickup ?? widget.pickup!),
                  place(Icons.flag_rounded, _delivery?.address ?? widget.address!),
                  if (_delivery == null) ...[
                    field(_name, 'Recipient name'),
                    field(_phone, 'Recipient phone', TextInputType.phone),
                  ],
                  if (_searching) ...[
                    const LinearProgressIndicator(),
                    const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('Looking for riders…',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w800))),
                    for (final o in _offers) _offer(o),
                    const SizedBox(height: 10),
                  ],
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  _round(Icons.remove_rounded, -100),
                  Text(naira(_price),
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  _round(Icons.add_rounded, 100),
                ]),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(Icons.send_rounded, color: KivoColors.text),
                    title: Text('Auto-accept offer of ${naira(_price)}'),
                    value: _auto,
                    onChanged: _searching ? null : (v) => setState(() => _auto = v)),
                Row(children: [
                  Icon(Icons.payments_outlined, color: KivoColors.text),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                        onPressed: _busy
                            ? null
                            : !_searching
                                ? _find
                                : () => _run(() async {
                                      await db.rpc('cancel_price', params: {'p_delivery': _id});
                                      _timer?.cancel();
                                      setState(() {
                                        _searching = false;
                                        _offers = [];
                                      });
                                    }),
                        child: Text(_searching ? 'Finding riders… tap to cancel' : 'Find riders')),
                  ),
                ]),
                  if (_delivery != null)
                    TextButton(onPressed: _track, child: const Text('Choose my own rider')),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

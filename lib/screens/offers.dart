import 'dart:async';
import 'package:flutter/material.dart';
import '../data.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';

/// Name a price, then choose from the riders who answer.
class OfferScreen extends StatefulWidget {
  const OfferScreen(this.delivery, {super.key});
  final Delivery delivery;
  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  late int _price = widget.delivery.fee > 0 ? widget.delivery.fee : 1500;
  bool _auto = false, _searching = false, _busy = false;
  List<Map<String, dynamic>> _offers = [];
  RouteInfo? _route;
  Timer? _timer;
  String get _id => widget.delivery.id;

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    final a = widget.delivery.pickupPoint, b = widget.delivery.dropoffPoint;
    if (a == null || b == null) return;
    try {
      final road = await findRoute(a, b);
      if (mounted) setState(() => _route = road);
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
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
    try {
      final rows = await db.rpc('offers_for', params: {'p_delivery': _id}) as List;
      await store.refresh(_id);
      if (!mounted) return;
      // Auto-accept may already have given the delivery to a rider.
      if (store.deliveries.any((d) => d.id == _id && d.riderStage != null)) {
        _timer?.cancel();
        Navigator.pop(context);
        return;
      }
      setState(() => _offers = List<Map<String, dynamic>>.from(rows));
    } catch (_) {}
  }

  Future<void> _find() => _run(() async {
        await db.rpc('ask_price',
            params: {'p_delivery': _id, 'p_price': _price, 'p_auto': _auto});
        setState(() => _searching = true);
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
      });

  Widget _round(IconData icon, int change) => IconButton.filledTonal(
      tooltip: change < 0 ? 'Lower price' : 'Raise price',
      onPressed: _searching || _price + change < 100 ? null : () => setState(() => _price += change),
      icon: Icon(icon, color: KivoColors.text));

  Widget _offer(Map<String, dynamic> o) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: KivoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(naira(o['price'] as int),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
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
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await db.rpc('decline_offer',
                                  params: {'p_delivery': _id, 'p_user': o['user_id']});
                              await _poll();
                            }),
                    child: const Text('Decline')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await db.rpc('accept_offer',
                                  params: {'p_delivery': _id, 'p_user': o['user_id']});
                              await _poll();
                            }),
                    child: const Text('Accept')),
              ),
            ]),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = widget.delivery;
    Widget place(IconData icon, String text) => ListTile(
        dense: true,
        leading: Icon(icon, color: KivoColors.text),
        title: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis));
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: LiveMap(
              pickup: widget.delivery.pickupPoint,
              dropoff: widget.delivery.dropoffPoint,
              route: _route,
              bottomPadding: 280),
        ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: KivoCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  place(Icons.emoji_people_rounded, d.pickup),
                  place(Icons.flag_rounded, d.address),
                ]),
              ),
            ),
            Expanded(
              child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [for (final o in _offers) _offer(o)]),
            ),
            const Align(alignment: Alignment.centerLeft, child: RoundBackButton()),
            Container(
              color: KivoColors.card,
              padding: const EdgeInsets.all(14),
              child: Column(children: [
                const Row(children: [
                  Icon(Icons.two_wheeler_rounded, size: 34),
                  SizedBox(width: 12),
                  Text('Express Delivery', style: TextStyle(fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 10),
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
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

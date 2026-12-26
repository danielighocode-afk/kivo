import 'dart:async';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../data.dart';
import '../rating.dart';
import '../maps.dart';
import '../rider_picture.dart';
import '../shared.dart';
import '../theme.dart';
import 'create_delivery.dart';
import 'picker.dart';
import 'tracking.dart';
import 'verification.dart';

/// How long a rider has to answer a request.
const _answerSeconds = 90;

/// Find an independent rider: see who is near, pick one, send the delivery, wait.
class FindRiderScreen extends StatefulWidget {
  const FindRiderScreen({super.key});

  @override
  State<FindRiderScreen> createState() => _FindRiderScreenState();
}

class _FindRiderScreenState extends State<FindRiderScreen> {
  List<RiderCard> _riders = [];
  bool _loaded = false;
  String? _loadError;

  /// The rider whose profile is open.
  RiderCard? _selected;
  RouteInfo? _riderRoute;

  // Set while a request is out.
  RiderCard? _asked;
  String? _deliveryId;
  DateTime? _askedAt;
  RouteInfo? _route;
  String? _failed;
  bool _busy = false;

  /// Riders who already declined or did not answer this delivery.
  final Set<String> _tried = {};

  Timer? _timer;
  int _ticks = 0;
  bool _polling = false;

  bool get _waiting => _asked != null && _failed == null;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    _ticks++;
    if (_waiting) {
      setState(() {}); // moves the progress bar
      if (_ticks % 4 == 0) _checkAnswer();
    } else if (_ticks % 8 == 0) {
      _load();
    }
  }

  LatLng get _from {
    final d = store.deliveryById(_deliveryId);
    return d?.pickupPoint ?? store.business?.point ?? beninCity;
  }

  double _km(RiderCard r) => const Distance().as(LengthUnit.Meter, _from, r.point!) / 1000;

  String _away(RiderCard r) {
    final km = _km(r);
    return km < 1 ? '${(km * 1000).round()} m away' : '${km.toStringAsFixed(1)} km away';
  }

  Future<void> _load() async {
    try {
      final riders = await store.independentRiders();
      if (!mounted) return;
      riders.sort((a, b) => _km(a).compareTo(_km(b)));
      setState(() {
        _riders = riders;
        _loaded = true;
        _loadError = null;
        if (_selected != null) {
          _selected = riders.where((r) => r.userId == _selected!.userId).firstOrNull;
          if (_selected == null) _riderRoute = null;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = errorText(e));
    }
  }

  Future<void> _select(RiderCard r) async {
    if (_asked != null) return;
    setState(() {
      _selected = r;
      _riderRoute = null;
    });
    try {
      final route = await findRoute(r.point!, _from);
      if (mounted && _selected?.userId == r.userId) setState(() => _riderRoute = route);
    } catch (_) {
      // The straight-line distance still shows.
    }
  }

  /// Delivery details come after the rider: attach a waiting one or type a new one.
  Future<void> _choose(RiderCard r) async {
    if (store.business?.address == null) {
      toast(context, 'Add your business address first');
      await push<void>(context, const VerificationScreen());
      return;
    }
    final pending = store.deliveries
        .where((d) => d.status == DeliveryStatus.pending && d.riderStage == null)
        .toList();
    var id = '';
    if (pending.isNotEmpty) {
      final picked = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle('What should ${r.name} deliver?'),
                KivoTile(
                  icon: Icons.add_rounded,
                  title: 'New delivery details',
                  onTap: () => Navigator.pop(sheet, ''),
                ),
                const SectionTitle('Or attach a pending delivery'),
                for (final d in pending)
                  KivoTile(
                    icon: Icons.inventory_2_rounded,
                    title: '${d.code} · ${naira(d.fee)}',
                    subtitle: '${d.recipient} · ${d.address}',
                    onTap: () => Navigator.pop(sheet, d.id),
                  ),
              ],
            ),
          ),
        ),
      );
      if (picked == null || !mounted) return;
      id = picked;
    }
    if (id.isEmpty) {
      final created =
          await push<Delivery>(context, const CreateDeliveryScreen(forRider: true));
      if (created == null || !mounted) return;
      id = created.id;
    }
    final d = store.deliveryById(id);
    if (d == null) return;
    if (d.pickupPoint == null || d.dropoffPoint == null) {
      await _editPoints(d);
      if (!mounted) return;
      if (store.deliveryById(id)?.pickupPoint == null) return;
    }
    if (d.fee <= 0) {
      toast(context, 'Set a delivery price on that delivery first');
      await push<void>(context, TrackingScreen(deliveryId: id));
      return;
    }
    _tried.clear();
    await _send(r, id);
  }

  Future<void> _send(RiderCard r, String deliveryId) async {
    setState(() => _busy = true);
    try {
      await store.requestRider(deliveryId, r.userId);
      if (!mounted) return;
      setState(() {
        _asked = r;
        _deliveryId = deliveryId;
        _askedAt = DateTime.now();
        _failed = null;
        _selected = null;
        _riderRoute = null;
      });
      _loadRoute();
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadRoute() async {
    final d = store.deliveryById(_deliveryId);
    final from = d?.pickupPoint, to = d?.dropoffPoint;
    if (from == null || to == null) return;
    try {
      final route = await findRoute(from, to);
      if (mounted) setState(() => _route = route);
    } catch (_) {
      // The pins still show without the road.
    }
  }

  Future<void> _checkAnswer() async {
    final id = _deliveryId;
    if (_polling || _busy || id == null) return;
    _polling = true;
    try {
      await store.refresh(id);
      if (!mounted || !_waiting || _deliveryId != id) return;
      final d = store.deliveryById(id)!;
      if (d.riderStage != null) {
        _timer?.cancel();
        Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => TrackingScreen(deliveryId: id)));
      } else if (d.status != DeliveryStatus.pending) {
        _reset();
      } else if (d.riderId == null) {
        _fail('${_asked!.name} declined');
      } else if (DateTime.now().difference(_askedAt!).inSeconds >= _answerSeconds) {
        _fail('${_asked!.name} didn\'t answer');
      }
    } catch (_) {
      // Offline for a moment; the next tick tries again.
    } finally {
      _polling = false;
    }
  }

  void _fail(String why) {
    _tried.add(_asked!.userId);
    setState(() => _failed = why);
    _load();
  }

  void _reset() {
    setState(() {
      _asked = null;
      _deliveryId = null;
      _failed = null;
      _route = null;
    });
    _load();
  }

  /// Takes the request back. False if it could not, for example when offline.
  Future<bool> _withdraw() async {
    setState(() => _busy = true);
    try {
      await store.cancelRiderRequest(_deliveryId!);
      final stage = store.deliveryById(_deliveryId)?.riderStage;
      if (stage != null) {
        if (mounted) toast(context, 'The rider has just accepted');
        return false;
      }
      return true;
    } catch (e) {
      if (mounted) toast(context, errorText(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backToList() async {
    if (await _withdraw() && mounted) _reset();
  }

  Future<void> _nextClosest() async {
    final id = _deliveryId!;
    if (!await _withdraw() || !mounted) return;
    await _load();
    if (!mounted) return;
    final next = _riders.where((r) => !_tried.contains(r.userId)).firstOrNull;
    if (next == null) {
      toast(context, 'No other rider is free nearby right now');
      _reset();
      return;
    }
    await _send(next, id);
  }

  Future<void> _editPoints(Delivery d) async {
    final from = await pickLocation(context,
        title: 'Where is the pickup?',
        start: d.pickupPoint ?? store.business?.point,
        query: d.pickup);
    if (from == null || !mounted) return;
    var to = d.dropoffPoint;
    to ??= await pickLocation(context,
        title: 'Where is the drop-off?', start: from, query: d.address);
    if (to == null || !mounted) return;
    try {
      await store.setPoints(d, from, to);
      await _loadRoute();
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final d = store.deliveryById(_deliveryId);
    final shown = _asked != null && _failed == null
        ? [_riders.where((r) => r.userId == _asked!.userId).firstOrNull ?? _asked!]
        : _riders;
    return Scaffold(
      body: Stack(
        children: [
          LiveMap(
            centre: store.business?.point,
            bottomPadding: height * 0.42,
            pickup: d?.pickupPoint,
            dropoff: d?.dropoffPoint,
            route: _route,
            riderRoute: _riderRoute,
            onRiderTap: (i) => _select(shown[i]),
            riders: [for (final r in shown) MapRider(r.point!)],
          ),
          const SafeArea(
            child: Padding(padding: EdgeInsets.all(12), child: RoundBackButton()),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              constraints: BoxConstraints(maxHeight: height * 0.55),
              decoration: BoxDecoration(
                color: KivoColors.card,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 20)],
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: _asked != null
                      ? _requestPanel()
                      : _selected != null
                          ? _profilePanel(_selected!)
                          : _listPanel(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(String text) =>
      Text(text, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800));

  Widget _muted(String text) => Text(text, style: TextStyle(color: KivoColors.muted));

  Widget _badge(RiderCard r) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
            child: Text(r.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        if (r.verified) ...[
          const SizedBox(width: 4),
          const Icon(Icons.verified_rounded, size: 18, color: KivoColors.green),
        ],
      ]);

  Widget _listPanel() {
    final count = _riders.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(!_loaded
            ? 'Looking for riders…'
            : count == 0
                ? 'No riders online yet'
                : '$count ${count == 1 ? 'rider' : 'riders'} available'),
        _muted(_loadError ??
            (count == 0
                ? 'Verified riders who are online nearby show here.'
                : 'Tap a rider to see their profile.')),
        const SizedBox(height: 12),
        for (final r in _riders)
          KivoTile(
            leading: RiderPicture(r),
            title: r.name,
            subtitle: '${_away(r)} · ${r.own ? 'Your rider' : r.vehicle}',
            onTap: () => _select(r),
          ),
      ],
    );
  }

  Widget _profilePanel(RiderCard r) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            RiderPicture(r, radius: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _badge(r),
                _muted(r.vehicle),
                RatingLine(r.userId),
                _muted('${r.completed} completed '
                    '${r.completed == 1 ? 'delivery' : 'deliveries'}'),
                if (r.own) _muted('Your rider'),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Text(
              _riderRoute == null
                  ? _away(r)
                  : '${_riderRoute!.km.toStringAsFixed(1)} km · '
                      '~${_riderRoute!.minutes} min to pickup',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          FilledButton(
              onPressed: _busy ? null : () => _choose(r), child: Text('Choose ${r.name}')),
          TextButton(
              onPressed: () => setState(() {
                    _selected = null;
                    _riderRoute = null;
                  }),
              child: const Text('Back to all riders')),
        ],
      );

  Widget _requestPanel() {
    final r = _asked!;
    final d = store.deliveryById(_deliveryId);
    final waited = DateTime.now().difference(_askedAt!).inSeconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(_failed ?? 'Rider found'),
        _muted(_failed == null
            ? 'Waiting for ${r.name} to confirm the delivery'
            : 'Choose what to do next.'),
        const SizedBox(height: 12),
        if (_failed == null) ...[
          LinearProgressIndicator(
              value: (waited / _answerSeconds).clamp(0, 1).toDouble(),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: KivoColors.lavender,
              color: KivoColors.purple),
          const SizedBox(height: 14),
        ],
        KivoTile(leading: RiderPicture(r), title: r.name, subtitle: r.vehicle),
        if (d != null)
          KivoTile(
              icon: Icons.payments_rounded,
              title: naira(d.fee),
              subtitle: '${d.code} · ${d.address}'),
        if (_failed == null) ...[
          if (d != null)
            TextButton(
                onPressed: _busy ? null : () => _editPoints(d),
                child: const Text('Edit pickup')),
          TextButton(
            onPressed: _busy ? null : _backToList,
            style: TextButton.styleFrom(foregroundColor: KivoColors.red),
            child: const Text('Cancel request'),
          ),
        ] else ...[
          FilledButton(
              onPressed: _busy ? null : _nextClosest,
              child: const Text('Next closest rider')),
          TextButton(
              onPressed: _busy ? null : _backToList, child: const Text('Back to the list')),
        ],
      ],
    );
  }
}

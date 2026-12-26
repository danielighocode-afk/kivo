import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../data.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';
import 'create_delivery.dart';
import 'picker.dart';

enum _End { pickup, dropoff }

/// "Where are you delivering to?": pickup and drop-off with suggestions.
/// The map sits underneath from the start, so it has loaded when it is shown.
class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key, this.dropoff});

  /// A recent place picked on the screen before this one.
  final Suggestion? dropoff;

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  final _map = MapController();
  late final _text = {
    _End.pickup: TextEditingController(text: store.business?.address ?? ''),
    _End.dropoff: TextEditingController(),
  };
  final _focus = {_End.pickup: FocusNode(), _End.dropoff: FocusNode()};
  late final Map<_End, LatLng?> _point = {
    _End.pickup: store.business?.point,
    _End.dropoff: null,
  };

  late _End _active = _point[_End.pickup] == null ? _End.pickup : _End.dropoff;
  bool _editing = true;
  bool _searching = false;
  bool _failed = false;
  List<Suggestion> _results = [];
  RouteInfo? _route;
  bool _routing = false;
  Timer? _wait;
  int _search = 0;
  int _routeRequest = 0;
  String _session = _newSession();

  static String _newSession() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
  }

  LatLng get _near => _point[_End.pickup] ?? beninCity;

  @override
  void initState() {
    super.initState();
    final chosen = widget.dropoff;
    if (chosen != null) {
      _text[_End.dropoff]!.text = chosen.name;
      _point[_End.dropoff] = chosen.point;
    }
    for (final end in _End.values) {
      _focus[end]!.addListener(() {
        if (!_focus[end]!.hasFocus) return;
        _wait?.cancel();
        _search++;
        setState(() {
          _active = end;
          _editing = true;
          _results = [];
          _searching = false;
          _failed = false;
        });
        // A field still waiting for its pin searches what is already in it.
        if (_point[end] == null) _typed(_text[end]!.text);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_point[_End.pickup] != null && _point[_End.dropoff] != null) {
        _showRoute();
      } else {
        _focus[_active]!.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    for (final c in _text.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _typed(String value) {
    _wait?.cancel();
    final query = value.trim();
    final request = ++_search;
    setState(() {
      _failed = false;
      _searching = query.length > 2;
      if (query.length <= 2) _results = [];
    });
    if (query.length <= 2) return;
    // Wait for a pause in typing before asking Mapbox.
    _wait = Timer(const Duration(milliseconds: 350), () async {
      try {
        final found = await suggestPlaces(query, _near, _session);
        if (!mounted || request != _search) return;
        setState(() {
          _results = found;
          _searching = false;
        });
      } catch (_) {
        if (!mounted || request != _search) return;
        setState(() {
          _results = [];
          _searching = false;
          _failed = true;
        });
      }
    });
  }

  /// Drop-off (or pickup) places from earlier deliveries. No search needed.
  List<Suggestion> get _recent {
    final seen = <String>{};
    final pickup = _active == _End.pickup;
    final home = store.business;
    return [
      if (pickup && home?.point != null && home?.address != null && seen.add(home!.address!))
        Suggestion(home.address!, 'Your business address', point: home.point),
      for (final d in store.deliveries)
        if ((pickup ? d.pickupPoint : d.dropoffPoint) != null &&
            seen.add(pickup ? d.pickup : d.address))
          Suggestion(pickup ? d.pickup : d.address, 'Used before',
              point: pickup ? d.pickupPoint : d.dropoffPoint),
    ].take(6).toList();
  }

  Future<void> _choose(Suggestion s) async {
    final end = _active;
    try {
      var point = s.point;
      if (point == null) {
        point = await retrievePlace(s.id!, _session);
        _session = _newSession();
      }
      if (mounted) _set(end, point, s.name);
    } catch (_) {
      if (mounted) toast(context, 'Could not open that place. Check your internet and try again.');
    }
  }

  Future<void> _onMap() async {
    final end = _active;
    FocusScope.of(context).unfocus();
    final point = await pickLocation(context,
        title: end == _End.pickup ? 'Where is the pickup?' : 'Where is the drop-off?',
        start: _point[end] ?? _point[_End.pickup],
        query: _point[end] == null ? _text[end]!.text : '');
    if (point == null || !mounted) return;
    var name = _point[end] == null ? _text[end]!.text.trim() : '';
    if (name.isEmpty) {
      try {
        name = await nameOfPoint(point) ?? '';
      } catch (_) {
        // The pin is what matters; the name can be typed on the next screen.
      }
    }
    if (mounted) _set(end, point, name.isEmpty ? 'Pinned location' : name);
  }

  void _set(_End end, LatLng point, String name) {
    _wait?.cancel();
    _search++;
    setState(() {
      _point[end] = point;
      _text[end]!.text = name;
      _results = [];
      _searching = false;
      _route = null;
    });
    // Remember the business pin the first time it is chosen.
    if (end == _End.pickup && store.business?.point == null && name == store.business?.address) {
      store.saveBusinessPoint(point).catchError((Object e) {
        if (mounted) toast(context, errorText(e));
      });
    }
    final other = end == _End.pickup ? _End.dropoff : _End.pickup;
    if (_point[other] == null) {
      _focus[other]!.requestFocus();
    } else {
      _showRoute();
    }
  }

  Future<void> _showRoute() async {
    final from = _point[_End.pickup], to = _point[_End.dropoff];
    if (from == null || to == null) return;
    FocusScope.of(context).unfocus();
    final request = ++_routeRequest;
    setState(() {
      _editing = false;
      _routing = true;
    });
    try {
      final route = await findRoute(from, to);
      if (mounted && request == _routeRequest) setState(() => _route = route);
    } catch (_) {
      if (mounted) toast(context, 'Could not draw the route. You can still continue.');
    } finally {
      if (mounted && request == _routeRequest) setState(() => _routing = false);
    }
  }

  void _swap() {
    final point = _point[_End.pickup];
    final text = _text[_End.pickup]!.text;
    setState(() {
      _point[_End.pickup] = _point[_End.dropoff];
      _text[_End.pickup]!.text = _text[_End.dropoff]!.text;
      _point[_End.dropoff] = point;
      _text[_End.dropoff]!.text = text;
      _route = null;
    });
    _showRoute();
  }

  void _next() {
    push<void>(
      context,
      CreateDeliveryScreen(
        from: _point[_End.pickup],
        to: _point[_End.dropoff],
        pickupAddress: _text[_End.pickup]!.text.trim(),
        dropoffAddress: _text[_End.dropoff]!.text.trim(),
      ),
    );
  }

  Widget _input(_End end, String hint, Color color) => Row(
        children: [
          Icon(Icons.radio_button_checked_rounded, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _text[end],
              focusNode: _focus[end],
              textInputAction: TextInputAction.search,
              // Typing a new address clears the old pin.
              onChanged: (v) {
                setState(() {
                  _point[end] = null;
                  _route = null;
                });
                _typed(v);
              },
              onTap: () => setState(() => _editing = true),
              decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                suffixIcon: _text[end]!.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          setState(() {
                            _text[end]!.clear();
                            _point[end] = null;
                            _route = null;
                            _editing = true;
                          });
                          _focus[end]!.requestFocus();
                          _typed('');
                        },
                      ),
              ),
            ),
          ),
        ],
      );

  Widget _suggestions() {
    final typing = _point[_active] == null && _text[_active]!.text.trim().length > 2;
    final list = typing ? _results : _recent;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      children: [
        if (_point[_End.pickup] != null && _point[_End.dropoff] != null)
          PlaceRow(
              icon: Icons.route_rounded,
              place: Suggestion('Show route', ''),
              onTap: _showRoute),
        PlaceRow(
            icon: Icons.map_outlined,
            place: Suggestion('Choose on the map', ''),
            onTap: _onMap),
        if (_searching) const LinearProgressIndicator(),
        if (_failed)
          Text('Search failed. Check your internet, or choose on the map.',
              style: TextStyle(color: KivoColors.muted))
        else if (typing && !_searching && list.isEmpty)
          Text('Nothing found. Try the street or area, or choose on the map.',
              style: TextStyle(color: KivoColors.muted)),
        for (final s in list)
          PlaceRow(
              icon: s.id == null ? Icons.schedule_rounded : Icons.location_on_outlined,
              place: s,
              onTap: () => _choose(s)),
      ],
    );
  }

  Widget _header() => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
        color: KivoColors.background,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    icon: Icon(Icons.close_rounded, color: KivoColors.text),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  const Text('Route',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
                      decoration: BoxDecoration(
                        color: KivoColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: KivoColors.purple, width: 2),
                      ),
                      child: Stack(
                        children: [
                          // The line joining the two dots.
                          Positioned(
                              left: 9,
                              top: 34,
                              bottom: 34,
                              child: Container(width: 2, color: KivoColors.purple)),
                          Column(
                            children: [
                              _input(_End.pickup, 'Pickup location', KivoColors.purple),
                              const Divider(height: 1, indent: 32),
                              _input(_End.dropoff, 'Drop-off location', KivoColors.text),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Swap pickup and drop-off',
                    icon: Icon(Icons.swap_vert_rounded, color: KivoColors.text),
                    onPressed: _swap,
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _summary() {
    final route = _route;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: KivoColors.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _routing
                  ? 'Finding the route...'
                  : route == null
                      ? 'Route not available'
                      : '${route.km.toStringAsFixed(1)} km · about ${route.minutes} min',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _next, child: const Text('Continue')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: false,
        body: Column(
          children: [
            _header(),
            Expanded(
              child: Stack(
                children: [
                  // Always built, even while the suggestions cover it.
                  Positioned.fill(
                    child: LiveMap(
                      controller: _map,
                      centre: store.business?.point,
                      pickup: _point[_End.pickup],
                      dropoff: _point[_End.dropoff],
                      route: _route,
                      bottomPadding: 140,
                    ),
                  ),
                  if (_editing)
                    Positioned.fill(
                      child: ColoredBox(color: KivoColors.background, child: _suggestions()),
                    )
                  else
                    Positioned(left: 0, right: 0, bottom: 0, child: _summary()),
                ],
              ),
            ),
          ],
        ),
      );
}

/// A plain address line with a thin divider under it.
class PlaceRow extends StatelessWidget {
  const PlaceRow({super.key, required this.icon, required this.place, required this.onTap});

  final IconData icon;
  final Suggestion place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Row(children: [
          Icon(icon, color: KivoColors.text, size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: KivoColors.line))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(place.name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    if (place.detail.isNotEmpty)
                      Text(place.detail,
                          style: TextStyle(fontSize: 13, color: KivoColors.muted)),
                  ]),
                ),
                if (place.km != null)
                  Text('${place.km!.toStringAsFixed(1)} km',
                      style: TextStyle(fontSize: 12, color: KivoColors.muted)),
              ]),
            ),
          ),
        ]),
      );
}

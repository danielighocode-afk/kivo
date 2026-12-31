import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'config.dart';
import 'motion.dart';
import 'theme.dart';

/// Used only until the phone or the business gives us a real position.
const beninCity = LatLng(6.3350, 5.6037);

class RouteInfo {
  RouteInfo(this.points, this.km, this.minutes);

  final List<LatLng> points;
  final double km;
  final int minutes;
}

class Place {
  Place(this.name, this.point);

  final String name;
  final LatLng point;
}

Future<Map<String, dynamic>> _get(Uri url) async {
  final response = await http.get(url).timeout(const Duration(seconds: 15));
  if (response.statusCode != 200) throw Exception('Mapbox ${response.statusCode}');
  return jsonDecode(response.body) as Map<String, dynamic>;
}

/// Address suggestions near [near]. Used to move the map, then the pin is adjusted.
Future<List<Place>> searchPlaces(String query, LatLng near) async {
  final json = await _get(Uri.https('api.mapbox.com', '/search/geocode/v6/forward', {
    'q': query,
    'country': 'ng',
    'limit': '5',
    'proximity': '${near.longitude},${near.latitude}',
    'access_token': mapboxToken,
  }));
  return [
    for (final f in json['features'] as List<dynamic>)
      Place(
        (f['properties']['full_address'] ?? f['properties']['name'] ?? query) as String,
        LatLng((f['geometry']['coordinates'][1] as num).toDouble(),
            (f['geometry']['coordinates'][0] as num).toDouble()),
      ),
  ];
}

Future<RouteInfo?> findRoute(LatLng from, LatLng to) async {
  final path = '/directions/v5/mapbox/driving/'
      '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
  final json = await _get(Uri.https('api.mapbox.com', path, {
    'geometries': 'geojson',
    'overview': 'full',
    'access_token': mapboxToken,
  }));
  final routes = json['routes'] as List<dynamic>;
  if (routes.isEmpty) return null;
  final route = routes.first as Map<String, dynamic>;
  final points = [
    for (final c in route['geometry']['coordinates'] as List<dynamic>)
      LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
  ];
  return RouteInfo(
      points, (route['distance'] as num) / 1000, ((route['duration'] as num) / 60).round());
}

/// Asks for permission when needed. Null if location is off or refused.
Future<bool> allowLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) return false;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  return permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always;
}

/// A rider on the map. The KIVO Rider app will supply these.
class MapRider {
  MapRider(this.point);

  final LatLng point;
}

/// A full-screen, Bolt-style map: your live position, route, pins and riders.
class LiveMap extends StatefulWidget {
  const LiveMap({
    super.key,
    this.pickup,
    this.dropoff,
    this.route,
    this.riderRoute,
    this.riders = const [],
    this.onRiderTap,
    this.controller,
    this.onMoved,
    this.centre,
    this.bottomPadding = 0,
  });

  final LatLng? pickup;
  final LatLng? dropoff;
  final RouteInfo? route;

  /// From the rider to their next stop.
  final RouteInfo? riderRoute;
  final List<MapRider> riders;

  /// Makes riders tappable; gets the rider's position in [riders].
  final ValueChanged<int>? onRiderTap;
  final MapController? controller;
  final ValueChanged<LatLng>? onMoved;
  final LatLng? centre;

  /// Height covered by a bottom panel, so buttons and routes stay visible.
  final double bottomPadding;

  @override
  State<LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<LiveMap> with TickerProviderStateMixin {
  late final MapController _map = widget.controller ?? MapController();
  late final AnimationController _draw =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  late final AnimationController _fly =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  StreamSubscription<Position>? _positions;
  LatLng? _me;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _draw.forward();
    _follow();
  }

  Future<void> _follow() async {
    try {
      if (!await allowLocation() || !mounted) return;
      _positions = Geolocator.getPositionStream(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 5),
      ).listen(
        (p) {
          if (mounted) setState(() => _me = LatLng(p.latitude, p.longitude));
        },
        onError: (Object _) {},
      );
    } catch (_) {
      // The map still works without the blue dot.
    }
  }

  @override
  void didUpdateWidget(LiveMap old) {
    super.didUpdateWidget(old);
    final newRoute = old.route != widget.route && widget.route != null;
    if (newRoute) _draw.forward(from: 0);
    // Fit once when the rider first appears, then leave the map where it is.
    if (newRoute || (old.riderRoute == null && widget.riderRoute != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _ready) _fit();
      });
    }
  }

  @override
  void dispose() {
    _positions?.cancel();
    _draw.dispose();
    _fly.dispose();
    super.dispose();
  }

  List<LatLng> get _important => [
        if (widget.pickup != null) widget.pickup!,
        if (widget.dropoff != null) widget.dropoff!,
        ...?widget.route?.points,
        ...?widget.riderRoute?.points,
      ];

  CameraFit? get _cameraFit => _important.length < 2
      ? null
      : CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(_important),
          padding: EdgeInsets.fromLTRB(60, 130, 60, widget.bottomPadding + 60),
          maxZoom: 16.5,
        );

  void _fit() {
    final fit = _cameraFit;
    if (fit != null) _map.fitCamera(fit);
  }

  /// Glides the camera to a point.
  void _glide(LatLng to, double zoom) {
    final from = _map.camera.center;
    final fromZoom = _map.camera.zoom;
    final curve = CurvedAnimation(parent: _fly, curve: Curves.easeInOutCubic);
    void step() {
      final t = curve.value;
      _map.move(
        LatLng(from.latitude + (to.latitude - from.latitude) * t,
            from.longitude + (to.longitude - from.longitude) * t),
        fromZoom + (zoom - fromZoom) * t,
      );
    }

    _fly
      ..reset()
      ..addListener(step);
    _fly.forward().whenComplete(() => _fly.removeListener(step));
  }

  Future<void> _locateMe() async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
    if (_me == null) {
      try {
        if (!await allowLocation()) {
          say('Turn on location and allow KIVO to use it');
          return;
        }
        // Wait for a real position; the live stream may not have one yet.
        Position? found;
        try {
          found = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                  accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
        } catch (_) {
          found = await Geolocator.getLastKnownPosition();
        }
        if (!mounted) return;
        final spot = found;
        if (spot != null) setState(() => _me = LatLng(spot.latitude, spot.longitude));
        if (_positions == null) await _follow();
      } catch (_) {
        // Reported below.
      }
    }
    if (!mounted) return;
    if (_me != null) {
      _glide(_me!, 16.5);
    } else {
      say('Could not find your location yet. Try again.');
    }
  }

  Marker _pin(LatLng point, String label, Color color) => Marker(
        point: point,
        width: 150,
        height: 78,
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
              child: Text(label,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            Container(width: 2, height: 16, color: color),
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 5)),
            ),
          ],
        ),
      );

  Widget _button(IconData icon, String tip, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Pressable(
          onTap: onTap,
          child: Tooltip(
            message: tip,
            child: CircleAvatar(
              radius: 23,
              backgroundColor: KivoColors.card,
              child: Icon(icon, color: KivoColors.text),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final style = KivoColors.dark ? 'dark-v11' : 'streets-v12';
    final route = widget.route;
    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: widget.centre ?? widget.pickup ?? beninCity,
            initialZoom: 15,
            initialCameraFit: _cameraFit,
            minZoom: 4,
            maxZoom: 19,
            onMapReady: () => _ready = true,
            onPositionChanged: (camera, byHand) => widget.onMoved?.call(camera.center),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://api.mapbox.com/styles/v1/mapbox/$style/tiles/256/'
                  '{z}/{x}/{y}@2x?access_token=$mapboxToken',
              userAgentPackageName: 'com.kivo.kivo_business',
            ),
            if (route != null)
              AnimatedBuilder(
                animation: _draw,
                builder: (context, _) {
                  final shown = (route.points.length * _draw.value)
                      .ceil()
                      .clamp(0, route.points.length);
                  return PolylineLayer(polylines: [
                    if (shown > 1)
                      Polyline(
                        points: route.points.sublist(0, shown),
                        strokeWidth: 6,
                        color: KivoColors.purple,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                      ),
                  ]);
                },
              ),
            if (widget.riderRoute != null)
              PolylineLayer(polylines: [
                Polyline(
                  points: widget.riderRoute!.points,
                  strokeWidth: 5,
                  color: KivoColors.navy,
                  borderStrokeWidth: 2,
                  borderColor: Colors.white,
                ),
              ]),
            MarkerLayer(markers: [
              if (_me != null)
                Marker(point: _me!, width: 60, height: 60, child: const _MyDot()),
              if (widget.riders.length > 1 || widget.onRiderTap != null)
                for (final (i, r) in widget.riders.indexed)
                  Marker(
                    point: r.point,
                    width: 52,
                    height: 52,
                    child: GestureDetector(
                      onTap: () => widget.onRiderTap?.call(i),
                      child: Image.asset('assets/images/scooter.png'),
                    ),
                  ),
              if (widget.pickup != null) _pin(widget.pickup!, 'Pickup', KivoColors.navy),
              if (widget.dropoff != null)
                _pin(
                    widget.dropoff!,
                    route == null ? 'Drop-off' : 'Drop-off · ${route.minutes} min',
                    KivoColors.purple),
            ]),
            // A single rider glides between positions instead of jumping.
            if (widget.riders.length == 1 && widget.onRiderTap == null)
              TweenAnimationBuilder<LatLng>(
                tween: _LatLngTween(end: widget.riders.first.point),
                duration: const Duration(seconds: 8),
                builder: (context, point, child) => MarkerLayer(markers: [
                  Marker(point: point, width: 46, height: 46, rotate: true, child: child!),
                ]),
                child: Image.asset('assets/images/scooter.png'),
              ),
          ],
        ),
        Positioned(
          right: 14,
          bottom: widget.bottomPadding + 16,
          child: Column(
            children: [
              _button(Icons.explore_outlined, 'Point north', () => _map.rotate(0)),
              if (_important.length > 1)
                _button(Icons.route_rounded, 'Show whole route', _fit),
              _button(Icons.my_location_rounded, 'My location', _locateMe),
            ],
          ),
        ),
        Positioned(
          left: 10,
          bottom: widget.bottomPadding + 6,
          child: Text('© Mapbox © OpenStreetMap',
              style: TextStyle(fontSize: 10, color: KivoColors.text)),
        ),
      ],
    );
  }
}

class _LatLngTween extends Tween<LatLng> {
  _LatLngTween({super.end});

  @override
  LatLng lerp(double t) => LatLng(begin!.latitude + (end!.latitude - begin!.latitude) * t,
      begin!.longitude + (end!.longitude - begin!.longitude) * t);
}

/// The pulsing blue "you are here" dot.
class _MyDot extends StatefulWidget {
  const _MyDot();

  @override
  State<_MyDot> createState() => _MyDotState();
}

class _MyDotState extends State<_MyDot> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) => Container(
              width: 20 + 40 * _pulse.value,
              height: 20 + 40 * _pulse.value,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue.withValues(alpha: 0.3 * (1 - _pulse.value))),
            ),
          ),
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
                color: Colors.blue,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3)),
          ),
        ],
      );
}

/// One row under the search fields. [id] is looked up when tapped; [point] is
/// already known for recent places.
class Suggestion {
  Suggestion(this.name, this.detail, {this.id, this.point, this.km});

  final String name;
  final String detail;
  final String? id;
  final LatLng? point;
  final double? km;
}

/// Suggestions while typing: streets, areas and named places near [near].
/// Mapbox bills one [session] (several keystrokes and one pick) as one search.
Future<List<Suggestion>> suggestPlaces(String query, LatLng near, String session) async {
  final json = await _get(Uri.https('api.mapbox.com', '/search/searchbox/v1/suggest', {
    'q': query,
    'country': 'ng',
    'limit': '8',
    'proximity': '${near.longitude},${near.latitude}',
    'origin': '${near.longitude},${near.latitude}',
    'session_token': session,
    'access_token': mapboxToken,
  }));
  return [
    for (final s in json['suggestions'] as List<dynamic>)
      Suggestion(
        s['name'] as String,
        (s['full_address'] ?? s['place_formatted'] ?? '') as String,
        id: s['mapbox_id'] as String,
        km: s['distance'] == null ? null : (s['distance'] as num) / 1000,
      ),
  ];
}

/// The map point of a suggestion.
Future<LatLng> retrievePlace(String id, String session) async {
  final json = await _get(Uri.https('api.mapbox.com', '/search/searchbox/v1/retrieve/$id', {
    'session_token': session,
    'access_token': mapboxToken,
  }));
  final c = (json['features'] as List<dynamic>).first['geometry']['coordinates'] as List<dynamic>;
  return LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
}

/// A readable name for a pin chosen on the map. Null if there is none.
Future<String?> nameOfPoint(LatLng p) async {
  final json = await _get(Uri.https('api.mapbox.com', '/search/geocode/v6/reverse', {
    'longitude': '${p.longitude}',
    'latitude': '${p.latitude}',
    'access_token': mapboxToken,
  }));
  final features = json['features'] as List<dynamic>;
  if (features.isEmpty) return null;
  final properties = features.first['properties'] as Map<String, dynamic>;
  return (properties['full_address'] ?? properties['name']) as String?;
}

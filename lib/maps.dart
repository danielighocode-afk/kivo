import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'config.dart';
import 'theme.dart';

class RouteInfo {
  RouteInfo(this.from, this.to, this.points, this.km, this.minutes);

  final LatLng from;
  final LatLng to;
  final List<LatLng> points;
  final double km;
  final int minutes;
}

Future<Map<String, dynamic>> _get(Uri url) async {
  final response = await http.get(url).timeout(const Duration(seconds: 15));
  if (response.statusCode != 200) throw Exception('Mapbox ${response.statusCode}');
  return jsonDecode(response.body) as Map<String, dynamic>;
}

Future<LatLng?> _locate(String address) async {
  final json = await _get(Uri.https('api.mapbox.com', '/search/geocode/v6/forward', {
    'q': address,
    'country': 'ng',
    'limit': '1',
    'access_token': mapboxToken,
  }));
  final features = json['features'] as List<dynamic>;
  if (features.isEmpty) return null;
  final c = features.first['geometry']['coordinates'] as List<dynamic>;
  return LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
}

/// The driving route between two written addresses, or null if not found.
Future<RouteInfo?> findRoute(String pickup, String dropoff) async {
  final from = await _locate(pickup);
  final to = await _locate(dropoff);
  if (from == null || to == null) return null;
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
  return RouteInfo(from, to, points, (route['distance'] as num) / 1000,
      ((route['duration'] as num) / 60).round());
}

class RouteMap extends StatelessWidget {
  const RouteMap(this.route, {super.key});

  final RouteInfo route;

  Marker _pin(LatLng point, IconData icon, Color color) => Marker(
        point: point,
        width: 42,
        height: 42,
        child: CircleAvatar(backgroundColor: color, child: Icon(icon, color: Colors.white)),
      );

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCameraFit: CameraFit.bounds(
                bounds: LatLngBounds.fromPoints([route.from, route.to, ...route.points]),
                padding: const EdgeInsets.fromLTRB(50, 90, 50, 60),
                maxZoom: 16,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://api.mapbox.com/styles/v1/mapbox/light-v11/tiles/256/'
                    '{z}/{x}/{y}@2x?access_token=$mapboxToken',
                userAgentPackageName: 'com.kivo.kivo_business',
              ),
              PolylineLayer(polylines: [
                Polyline(points: route.points, strokeWidth: 5, color: KivoColors.purple),
              ]),
              MarkerLayer(markers: [
                _pin(route.from, Icons.storefront_rounded, KivoColors.navy),
                _pin(route.to, Icons.home_rounded, KivoColors.purple),
              ]),
            ],
          ),
          const Positioned(
            right: 8,
            bottom: 8,
            child: Text('© Mapbox © OpenStreetMap',
                style: TextStyle(fontSize: 10, color: KivoColors.navy)),
          ),
        ],
      );
}

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';

/// Move the map under the fixed pin, then confirm. Returns the chosen point.
Future<LatLng?> pickLocation(BuildContext context,
        {required String title, LatLng? start, String query = ''}) =>
    push<LatLng>(context, _PickerScreen(title: title, start: start, query: query));

class _PickerScreen extends StatefulWidget {
  const _PickerScreen({required this.title, this.start, required this.query});

  final String title;
  final LatLng? start;
  final String query;

  @override
  State<_PickerScreen> createState() => _PickerScreenState();
}

class _PickerScreenState extends State<_PickerScreen> {
  final _map = MapController();
  late final _search = TextEditingController(text: widget.query);
  late LatLng _centre = widget.start ?? beninCity;
  List<Place> _results = [];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    if (_search.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    try {
      final found = await searchPlaces(_search.text.trim(), _centre);
      if (!mounted) return;
      setState(() => _results = found);
      if (found.isEmpty) toast(context, 'Not found. Move the map to the spot instead.');
    } catch (e) {
      if (mounted) toast(context, 'Search failed. Check your internet connection.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            LiveMap(
              controller: _map,
              centre: widget.start,
              bottomPadding: 120,
              onMoved: (p) => _centre = p,
            ),
            // The tip of the pin sits exactly on the centre of the map.
            const IgnorePointer(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 48),
                  child: Icon(Icons.location_on, size: 48, color: KivoColors.purple),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const RoundBackButton(),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _search,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (_) => _find(),
                            decoration: InputDecoration(
                              hintText: 'Search street or area',
                              suffixIcon: IconButton(
                                  tooltip: 'Search',
                                  icon: const Icon(Icons.search_rounded),
                                  onPressed: _find),
                            ),
                          ),
                        ),
                      ],
                    ),
                    for (final place in _results)
                      Material(
                        color: KivoColors.card,
                        child: ListTile(
                          dense: true,
                          title: Text(place.name),
                          onTap: () {
                            _map.move(place.point, 17);
                            setState(() => _results = []);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                decoration: BoxDecoration(
                  color: KivoColors.card,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, _centre),
                        child: const Text('Confirm this spot'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

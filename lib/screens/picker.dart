import 'dart:async';
import 'dart:math';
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
  List<Suggestion> _results = [];
  String _session = _newSession();
  Timer? _wait;
  int _request = 0;

  static String _newSession() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Suggests places shortly after the person stops typing.
  void _typed(String text) {
    _wait?.cancel();
    _request++;
    if (text.trim().length < 3) {
      setState(() => _results = []);
      return;
    }
    _wait = Timer(const Duration(milliseconds: 400), _find);
  }

  Future<void> _find() async {
    _wait?.cancel();
    final query = _search.text.trim();
    if (query.isEmpty) return;
    final request = ++_request;
    try {
      final found = await suggestPlaces(query, _centre, _session);
      if (!mounted || request != _request) return;
      setState(() => _results = found);
      if (found.isEmpty) toast(context, 'Not found. Move the map to the spot instead.');
    } catch (_) {
      if (mounted && request == _request) {
        toast(context, 'Search failed. Check your internet connection.');
      }
    }
  }

  Future<void> _choose(Suggestion place) async {
    FocusScope.of(context).unfocus();
    _wait?.cancel();
    _request++;
    setState(() => _results = []);
    try {
      final point = await retrievePlace(place.id!, _session);
      _session = _newSession();
      if (mounted) _map.move(point, 17);
    } catch (_) {
      if (mounted) toast(context, 'Could not open that place. Check your internet and try again.');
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
                            onChanged: _typed,
                            onSubmitted: (_) => _find(),
                            decoration: InputDecoration(
                              hintText: 'Search a place or street',
                              suffixIcon: IconButton(
                                  tooltip: 'Search',
                                  icon: const Icon(Icons.search_rounded),
                                  onPressed: _find),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_results.isNotEmpty)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * 0.38),
                        child: Material(
                          color: KivoColors.card,
                          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                            for (final place in _results)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.place_outlined),
                                title: Text(place.name),
                                subtitle: Text(place.detail,
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                                onTap: () => _choose(place),
                              ),
                          ]),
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

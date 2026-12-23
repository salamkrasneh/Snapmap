import 'dart:async';
import 'package:flutter/material.dart';
import '../models/snapmap_models.dart';
import '../services/snapmap_service.dart';

/// Google Maps-style floating search bar for finding any place or POI on the map.
class MapSearchBar extends StatefulWidget {
  final List<PointOfInterest> pois;
  final String hintText;
  final void Function(double lat, double lng, String label, PointOfInterest? matchedPoi) onSelectLocation;

  const MapSearchBar({
    super.key,
    required this.pois,
    required this.onSelectLocation,
    this.hintText = 'Search any place (e.g. Abdali, Petra, Amman)...',
  });

  @override
  State<MapSearchBar> createState() => _MapSearchBarState();
}

class _MapSearchBarState extends State<MapSearchBar> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  List<Map<String, dynamic>> _onlineResults = [];
  List<PointOfInterest> _poiMatches = [];

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final q = value.trim().toLowerCase();
    setState(() {
      _poiMatches = q.isEmpty
          ? []
          : widget.pois
              .where((p) => p.title.toLowerCase().contains(q) || p.address.toLowerCase().contains(q))
              .take(3)
              .toList();
    });
    _debounce?.cancel();
    if (q.length < 2) {
      setState(() {
        _onlineResults = [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _runOnlineSearch(value));
  }

  Future<void> _runOnlineSearch(String query) async {
    if (query.trim().length < 2) return;
    setState(() => _searching = true);
    final results = await SnapmapService.searchPlacesOnline(query);
    if (!mounted) return;
    setState(() {
      _onlineResults = results;
      _searching = false;
    });
  }

  void _selectResult(double lat, double lng, String label, PointOfInterest? poi) {
    FocusScope.of(context).unfocus();
    setState(() {
      _ctrl.text = label;
      _onlineResults = [];
      _poiMatches = [];
    });
    widget.onSelectLocation(lat, lng, label, poi);
  }

  @override
  Widget build(BuildContext context) {
    final hasResults = _poiMatches.isNotEmpty || _onlineResults.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(28),
          color: Colors.white,
          child: TextField(
            controller: _ctrl,
            onChanged: _onChanged,
            onSubmitted: _runOnlineSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: widget.hintText,
              hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              prefixIcon: const Icon(Icons.search, color: Color(0xFF0284C7)),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : _ctrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18, color: Color(0xFF64748B)),
                          onPressed: () {
                            _ctrl.clear();
                            setState(() {
                              _onlineResults = [];
                              _poiMatches = [];
                            });
                          },
                        )
                      : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            ),
          ),
        ),
        if (hasResults)
          Container(
            margin: const EdgeInsets.only(top: 6),
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4))],
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                ..._poiMatches.map((poi) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.location_on, color: Color(0xFFFF2E63), size: 20),
                      title: Text(poi.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      subtitle: Text(
                        poi.address.isEmpty ? 'Snapmap Spot' : poi.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onTap: () => _selectResult(poi.lat, poi.lng, poi.title, poi),
                    )),
                ..._onlineResults.map((r) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined, color: Color(0xFF0284C7), size: 20),
                      title: Text(r['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      subtitle: Text(
                        r['displayName'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onTap: () => _selectResult(
                        r['lat'] as double,
                        r['lng'] as double,
                        r['name'] as String,
                        null,
                      ),
                    )),
              ],
            ),
          ),
      ],
    );
  }
}

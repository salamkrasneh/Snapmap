import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models/snapmap_models.dart';
import 'services/snapmap_service.dart';
import 'widgets/auth_and_onboarding.dart';
import 'widgets/map_search_bar.dart';
import 'widgets/poi_detail_sheet.dart';
import 'widgets/post_upload_sheet.dart';
import 'widgets/profile_tab.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: kSupabaseUrl,
    anonKey: kSupabaseAnonKey,
  );
  runApp(const SnapmapApp());
}

class SnapmapApp extends StatelessWidget {
  const SnapmapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Snapmap',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0284C7)),
        scaffoldBackgroundColor: const Color(0xFFF4F7FB),
      ),
      home: const SnapmapHome(),
    );
  }
}

class SnapmapHome extends StatefulWidget {
  const SnapmapHome({super.key});

  @override
  State<SnapmapHome> createState() => _SnapmapHomeState();
}

class _SnapmapHomeState extends State<SnapmapHome> {
  int _tabIndex = 0; // 0: Map, 1: Places, 2: Account
  final MapController _mapCtrl = MapController();

  List<PointOfInterest> _pois = [];
  bool _loadingPois = true;
  String _searchQuery = '';
  String _selectedCategory = 'all';

  double? _userLat;
  double? _userLng;
  double _centerLat = kDefaultLat;
  double _centerLng = kDefaultLng;

  PointOfInterest? _previewPoi;
  Map<String, dynamic>? _searchedPlace;
  UserProfile? _profile;
  StreamSubscription<AuthState>? _authSub;
  Completer<Map<String, double>?>? _pickCompleter;
  bool _isPickingOnMap = false;

  @override
  void initState() {
    super.initState();
    _loadPois();
    _loadProfile();
    _authSub = SnapmapService.client.auth.onAuthStateChange.listen((_) {
      _loadProfile();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showLocationPrompt();
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final user = SnapmapService.client.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _profile = null);
      return;
    }
    final data = await SnapmapService.client
        .from('profiles')
        .select('*')
        .eq('id', user.id)
        .maybeSingle();

    if (data != null && mounted) {
      final loaded = UserProfile.fromMap(data, email: user.email);
      setState(() => _profile = loaded);
      if (!loaded.onboarded && mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => OnboardingDialog(
            userId: loaded.id,
            username: loaded.username,
            onDone: _loadProfile,
          ),
        );
      }
    }
  }

  Future<void> _loadPois() async {
    setState(() => _loadingPois = true);
    try {
      final data = await SnapmapService.fetchPois(
        search: _searchQuery,
        category: _selectedCategory,
        userLat: _userLat,
        userLng: _userLng,
      );
      if (mounted) setState(() => _pois = data);
    } finally {
      if (mounted) setState(() => _loadingPois = false);
    }
  }

  void _showLocationPrompt() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Column(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: Color(0xFFF0F9FF),
              child: Icon(Icons.explore_outlined, size: 30, color: Color(0xFF0284C7)),
            ),
            SizedBox(height: 12),
            Text('Share Your Location', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'Allow Snapmap to access your location so we can generate a list of Points of Interest around your surroundings.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Color(0xFF475569)),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Not Now', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.of(context).pop();
              var perm = await Geolocator.checkPermission();
              if (perm == LocationPermission.denied) {
                perm = await Geolocator.requestPermission();
              }
              if (perm == LocationPermission.always ||
                  perm == LocationPermission.whileInUse) {
                final pos = await Geolocator.getCurrentPosition();
                if (mounted) {
                  setState(() {
                    _userLat = pos.latitude;
                    _userLng = pos.longitude;
                    _centerLat = pos.latitude;
                    _centerLng = pos.longitude;
                  });
                  _mapCtrl.move(LatLng(pos.latitude, pos.longitude), 13);
                  _loadPois();
                }
              }
            },
            child: const Text('Share My Location'),
          ),
        ],
      ),
    );
  }

  void _openAuth() {
    showDialog(
      context: context,
      builder: (_) => AuthDialog(onSuccess: _loadProfile),
    );
  }

  void _openUpload({PointOfInterest? preselected}) {
    if (_profile == null) {
      _openAuth();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PostUploadScreen(
          pois: _pois,
          preselectedPoi: preselected,
          initialLat: _centerLat,
          initialLng: _centerLng,
          userId: _profile!.id,
          onPickFromMap: () async {
            _pickCompleter = Completer<Map<String, double>?>();
            Navigator.of(context).pop();
            setState(() {
              _tabIndex = 0;
              _isPickingOnMap = true;
            });
            final picked = await _pickCompleter!.future;
            if (picked != null && mounted) {
              _openUploadWithCoords(picked['lat']!, picked['lng']!);
            }
            return picked;
          },
          onSuccess: () {
            _loadPois();
            _loadProfile();
          },
        ),
      ),
    );
  }

  void _openUploadWithCoords(double lat, double lng) {
    if (_profile == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PostUploadScreen(
          pois: _pois,
          initialCreateNew: true,
          initialLat: lat,
          initialLng: lng,
          userId: _profile!.id,
          onPickFromMap: () async => null,
          onSuccess: () {
            _loadPois();
            _loadProfile();
          },
        ),
      ),
    );
  }

  void _openPoiDetail(PointOfInterest poi) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PoiDetailSheet(
          poi: poi,
          currentUserId: _profile?.id,
          onUploadToPoi: () {
            Navigator.of(context).pop();
            _openUpload(preselected: poi);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        centerTitle: true,
        title: Text(
          'Snapmap',
          style: GoogleFonts.grandHotel(
            fontSize: 34,
            color: const Color(0xFF0284C7),
          ),
        ),
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          // Tab 1: Map
          Stack(
            children: [
              FlutterMap(
                mapController: _mapCtrl,
                options: MapOptions(
                  initialCenter: LatLng(_centerLat, _centerLng),
                  initialZoom: 12,
                  onTap: (_, latLng) {
                    if (_isPickingOnMap) {
                      setState(() {
                        _isPickingOnMap = false;
                        _centerLat = latLng.latitude;
                        _centerLng = latLng.longitude;
                      });
                      _pickCompleter?.complete({
                        'lat': latLng.latitude,
                        'lng': latLng.longitude,
                      });
                    } else {
                      setState(() => _previewPoi = null);
                    }
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.teamx.snapmap',
                  ),
                  MarkerLayer(
                    markers: [
                      if (_userLat != null && _userLng != null)
                        Marker(
                          point: LatLng(_userLat!, _userLng!),
                          width: 22,
                          height: 22,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                          ),
                        ),
                      ..._pois.map((poi) => Marker(
                            point: LatLng(poi.lat, poi.lng),
                            width: 28,
                            height: 28,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _previewPoi = poi;
                                  _searchedPlace = null;
                                  _centerLat = poi.lat;
                                  _centerLng = poi.lng;
                                });
                                _mapCtrl.move(LatLng(poi.lat, poi.lng), 13);
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: getCategoryMeta(poi.category).color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _previewPoi?.id == poi.id
                                        ? const Color(0xFF0F172A)
                                        : Colors.white,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                            ),
                          )),
                      if (_searchedPlace != null)
                        Marker(
                          point: LatLng(_searchedPlace!['lat'] as double, _searchedPlace!['lng'] as double),
                          width: 38,
                          height: 38,
                          child: const Icon(
                            Icons.location_on,
                            color: Color(0xFF0284C7),
                            size: 36,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (!_isPickingOnMap)
                Positioned(
                  top: 12,
                  left: 14,
                  right: 14,
                  child: MapSearchBar(
                    pois: _pois,
                    onSelectLocation: (lat, lng, label, matchedPoi) {
                      setState(() {
                        _centerLat = lat;
                        _centerLng = lng;
                        if (matchedPoi != null) {
                          _previewPoi = matchedPoi;
                          _searchedPlace = null;
                        } else {
                          _previewPoi = null;
                          _searchedPlace = {'lat': lat, 'lng': lng, 'label': label};
                        }
                      });
                      _mapCtrl.move(LatLng(lat, lng), 14.5);
                    },
                  ),
                ),
              if (_searchedPlace != null && _previewPoi == null && !_isPickingOnMap)
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 84,
                  child: Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    elevation: 8,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(Icons.place, color: Color(0xFF0284C7), size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _searchedPlace!['label'] as String,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${(_searchedPlace!['lat'] as double).toStringAsFixed(4)}, ${(_searchedPlace!['lng'] as double).toStringAsFixed(4)}',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () {
                              final lat = _searchedPlace!['lat'] as double;
                              final lng = _searchedPlace!['lng'] as double;
                              if (_profile == null) {
                                _openAuth();
                              } else {
                                _openUploadWithCoords(lat, lng);
                              }
                            },
                            child: const Text('Post Here'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(() => _searchedPlace = null),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_isPickingOnMap)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: const Color(0xFF0369A1),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Tap anywhere on the map to pin your post location',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() => _isPickingOnMap = false);
                            _pickCompleter?.complete(null);
                          },
                          child: const Text('Cancel', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_previewPoi != null && !_isPickingOnMap)
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 84,
                  child: Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    elevation: 8,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_previewPoi!.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          Text(
                            _previewPoi!.address.isNotEmpty
                                ? '${_previewPoi!.address} (${_previewPoi!.lat.toStringAsFixed(4)}, ${_previewPoi!.lng.toStringAsFixed(4)})'
                                : '${_previewPoi!.lat.toStringAsFixed(5)}, ${_previewPoi!.lng.toStringAsFixed(5)}',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF0284C7)),
                          ),
                          const Divider(),
                          Text('RECENT ACTIVITY (${_previewPoi!.postCount})',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                          if (_previewPoi!.recentPosts.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Text('No recent activity yet.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                            )
                          else
                            ..._previewPoi!.recentPosts.take(2).map((p) => Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: Image.network(p.imageUrl, width: 24, height: 24, fit: BoxFit.cover),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '@${p.authorUsername ?? 'user'}: ${p.caption.isEmpty ? 'Uploaded a photo' : p.caption}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => _openPoiDetail(_previewPoi!),
                              child: const Text('View Spot & Photos'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (!_isPickingOnMap)
                Positioned(
                  right: 16,
                  bottom: 18,
                  child: FloatingActionButton.extended(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    onPressed: () => _openUpload(),
                    icon: const Icon(Icons.add),
                    label: const Text('New Post', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
            ],
          ),

          // Tab 2: Places Search & Filter
          Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    TextField(
                      onChanged: (val) {
                        _searchQuery = val;
                        _loadPois();
                      },
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Search places by name or address...',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: _selectedCategory,
                      items: [
                        const DropdownMenuItem(value: 'all', child: Text('All Categories')),
                        ...kCategories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.label))),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _selectedCategory = v);
                          _loadPois();
                        }
                      },
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loadingPois
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: _pois.length,
                        itemBuilder: (_, i) {
                          final poi = _pois[i];
                          final cat = getCategoryMeta(poi.category);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: ListTile(
                              onTap: () => _openPoiDetail(poi),
                              title: Text(poi.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (poi.address.isNotEmpty) Text(poi.address, style: const TextStyle(fontSize: 12)),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${poi.postCount} photos', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                      if (poi.distanceMeters != null)
                                        Text(formatDistance(poi.distanceMeters),
                                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                                    ],
                                  ),
                                ],
                              ),
                              trailing: Chip(
                                label: Text(cat.label.split(' ').first, style: const TextStyle(color: Colors.white, fontSize: 10)),
                                backgroundColor: cat.color,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),

          // Tab 3: Account
          ProfileTab(
            profile: _profile,
            pois: _pois,
            onOpenAuth: _openAuth,
            onOpenUpload: () => _openUpload(),
            onProfileUpdated: _loadProfile,
            onSelectPoiOnMap: (poi) {
              setState(() {
                _tabIndex = 0;
                _centerLat = poi.lat;
                _centerLng = poi.lng;
              });
              _mapCtrl.move(LatLng(poi.lat, poi.lng), 13);
              _openPoiDetail(poi);
            },
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE0F2FE),
        onDestinationSelected: (idx) {
          setState(() => _tabIndex = idx);
          if (idx == 2 && _profile == null) {
            _openAuth();
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map, color: Color(0xFF0284C7)), label: 'Map'),
          NavigationDestination(icon: Icon(Icons.search_outlined), selectedIcon: Icon(Icons.search, color: Color(0xFF0284C7)), label: 'Places'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person, color: Color(0xFF0284C7)), label: 'Account'),
        ],
      ),
    );
  }
}

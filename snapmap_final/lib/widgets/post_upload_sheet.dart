import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../models/snapmap_models.dart';
import '../services/snapmap_service.dart';
import 'map_search_bar.dart';

class PostUploadScreen extends StatefulWidget {
  final List<PointOfInterest> pois;
  final PointOfInterest? preselectedPoi;
  final bool initialCreateNew;
  final double initialLat;
  final double initialLng;
  final String userId;
  final Future<Map<String, double>?> Function() onPickFromMap;
  final VoidCallback onSuccess;

  const PostUploadScreen({
    super.key,
    required this.pois,
    this.preselectedPoi,
    this.initialCreateNew = false,
    required this.initialLat,
    required this.initialLng,
    required this.userId,
    required this.onPickFromMap,
    required this.onSuccess,
  });

  @override
  State<PostUploadScreen> createState() => _PostUploadScreenState();
}

class _PostUploadScreenState extends State<PostUploadScreen> {
  bool _isNewPoi = false;
  String? _selectedPoiId;
  final _titleCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _captionCtrl = TextEditingController();
  String _category = 'nature';
  late double _lat;
  late double _lng;
  List<XFile> _files = [];
  bool _uploading = false;
  String? _error;
  PostItem? _existingUserPost;
  bool _appendToExisting = false;

  @override
  void initState() {
    super.initState();
    _lat = widget.initialLat;
    _lng = widget.initialLng;
    _isNewPoi = widget.initialCreateNew;
    if (widget.preselectedPoi != null) {
      _selectedPoiId = widget.preselectedPoi!.id;
      _isNewPoi = false;
    } else if (widget.pois.isNotEmpty) {
      _selectedPoiId = widget.pois.first.id;
    } else {
      _isNewPoi = true;
    }
    _checkExistingPost();
  }

  Future<void> _checkExistingPost() async {
    if (_isNewPoi || _selectedPoiId == null) {
      if (mounted) setState(() => _existingUserPost = null);
      return;
    }
    final found = await SnapmapService.findUserPostAtPoi(widget.userId, _selectedPoiId!);
    if (!mounted) return;
    setState(() {
      _existingUserPost = found;
      _appendToExisting = found != null;
    });
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(imageQuality: 90);
    if (picked.isNotEmpty) {
      setState(() {
        _files = [..._files, ...picked];
        _error = null;
      });
    }
  }

  Future<void> _captureFromCamera() async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 90);
    if (photo != null) {
      setState(() {
        _files = [..._files, photo];
        _error = null;
      });
    }
  }

  Future<void> _publish() async {
    if (_files.isEmpty) {
      setState(() => _error = 'Please select one or more photos.');
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });

    try {
      String? poiId = _selectedPoiId;
      if (_isNewPoi || widget.pois.isEmpty) {
        if (_titleCtrl.text.trim().isEmpty) {
          throw Exception('Location name is required.');
        }
        final created = await SnapmapService.createPoi(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          category: _category,
          address: _addressCtrl.text,
          lat: _lat,
          lng: _lng,
          userId: widget.userId,
        );
        poiId = created.id;
      }
      if (poiId == null) throw Exception('Select a Point of Interest.');

      if (!_isNewPoi && _existingUserPost != null && _appendToExisting) {
        await SnapmapService.appendPhotosToPost(
          existingPost: _existingUserPost!,
          userId: widget.userId,
          newFiles: _files,
          newCaption: _captionCtrl.text,
        );
      } else {
        await SnapmapService.uploadPostPhotos(
          poiId: poiId,
          userId: widget.userId,
          files: _files,
          caption: _captionCtrl.text,
        );
      }

      if (mounted) {
        Navigator.of(context).pop();
        widget.onSuccess();
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        title: const Text('Upload Geo-Tagged Post', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Location (Required)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('Existing POI')),
                  selected: !_isNewPoi,
                  onSelected: (_) => setState(() => _isNewPoi = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('+ New POI Location')),
                  selected: _isNewPoi,
                  onSelected: (_) => setState(() => _isNewPoi = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_isNewPoi && widget.pois.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: _selectedPoiId,
              isExpanded: true,
              items: widget.pois
                  .map((p) => DropdownMenuItem(value: p.id, child: Text(p.title, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) {
                setState(() => _selectedPoiId = v);
                _checkExistingPost();
              },
              decoration: const InputDecoration(
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
              ),
            ),
            if (_existingUserPost != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF7DD3FC)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'You already have a post here (${_existingUserPost!.photos.length} photos)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0369A1)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Add to Existing Post', style: TextStyle(fontSize: 12))),
                            selected: _appendToExisting,
                            onSelected: (_) => setState(() => _appendToExisting = true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Publish New Post', style: TextStyle(fontSize: 12))),
                            selected: !_appendToExisting,
                            onSelected: (_) => setState(() => _appendToExisting = false),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ]
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('New POI Details', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () async {
                          final picked = await Navigator.of(context).push<LatLng>(
                            MaterialPageRoute(
                              builder: (_) => MapPinPickerPage(
                                initialLat: _lat,
                                initialLng: _lng,
                                pois: widget.pois,
                              ),
                            ),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _isNewPoi = true;
                              _lat = picked.latitude;
                              _lng = picked.longitude;
                            });
                          }
                        },
                        icon: const Icon(Icons.location_on, size: 16),
                        label: const Text('Pin on Map'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(labelText: 'Location Name *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _addressCtrl,
                    decoration: const InputDecoration(labelText: 'Address / Area', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('lat_$_lat'),
                          initialValue: _lat.toStringAsFixed(6),
                          readOnly: true,
                          decoration: const InputDecoration(labelText: 'Latitude (Auto)', border: OutlineInputBorder(), filled: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('lng_$_lng'),
                          initialValue: _lng.toStringAsFixed(6),
                          readOnly: true,
                          decoration: const InputDecoration(labelText: 'Longitude (Auto)', border: OutlineInputBorder(), filled: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _category,
                    items: kCategories
                        .map((c) => DropdownMenuItem(value: c.id, child: Text(c.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                    decoration: const InputDecoration(labelText: 'Category *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _descCtrl,
                    maxLines: null,
                    minLines: 2,
                    decoration: const InputDecoration(labelText: 'Location Description', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          const Text('Photos (1 or more) *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _pickFromGallery,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF7DD3FC)),
                    ),
                    child: const Column(
                      children: [
                        Icon(Icons.photo_library_outlined, size: 28, color: Color(0xFF0284C7)),
                        SizedBox(height: 6),
                        Text('From Gallery', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0369A1))),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: _captureFromCamera,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF7DD3FC)),
                    ),
                    child: const Column(
                      children: [
                        Icon(Icons.camera_alt_outlined, size: 28, color: Color(0xFF0284C7)),
                        SizedBox(height: 6),
                        Text('Take Photo', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0369A1))),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_files.isNotEmpty)
            SizedBox(
              height: 84,
              child: ListView.separated(
                padding: const EdgeInsets.only(top: 10),
                scrollDirection: Axis.horizontal,
                itemCount: _files.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: kIsWeb
                          ? Image.network(_files[i].path, width: 74, height: 74, fit: BoxFit.cover)
                          : Image.file(File(_files[i].path), width: 74, height: 74, fit: BoxFit.cover),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: GestureDetector(
                        onTap: () => setState(() => _files.removeAt(i)),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                          child: const Icon(Icons.close, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 14),
          TextField(
            controller: _captionCtrl,
            maxLines: null,
            minLines: 2,
            decoration: const InputDecoration(
              labelText: 'Caption',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
            ),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _uploading ? null : _publish,
            child: _uploading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Publish Post', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class MapPinPickerPage extends StatefulWidget {
  final double initialLat;
  final double initialLng;
  final List<PointOfInterest> pois;

  const MapPinPickerPage({
    super.key,
    required this.initialLat,
    required this.initialLng,
    required this.pois,
  });

  @override
  State<MapPinPickerPage> createState() => _MapPinPickerPageState();
}

class _MapPinPickerPageState extends State<MapPinPickerPage> {
  final MapController _pickerMapCtrl = MapController();
  LatLng? _pickedPoint;
  bool _confirming = false;

  Future<void> _handleMapTap(LatLng latLng) async {
    if (_confirming) return;
    setState(() {
      _pickedPoint = latLng;
      _confirming = true;
    });
    await Future.delayed(const Duration(milliseconds: 650));
    if (mounted) {
      Navigator.of(context).pop(latLng);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pin New POI Location'),
        backgroundColor: const Color(0xFF0284C7),
        foregroundColor: Colors.white,
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _pickerMapCtrl,
            options: MapOptions(
              initialCenter: LatLng(widget.initialLat, widget.initialLng),
              initialZoom: 13,
              onTap: (_, latLng) => _handleMapTap(latLng),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.teamx.snapmap',
              ),
              MarkerLayer(
                markers: [
                  ...widget.pois.map(
                    (poi) => Marker(
                      point: LatLng(poi.lat, poi.lng),
                      width: 24,
                      height: 24,
                      child: Icon(
                        Icons.location_on,
                        color: getCategoryMeta(poi.category).color,
                        size: 22,
                      ),
                    ),
                  ),
                  if (_pickedPoint == null)
                    Marker(
                      point: LatLng(widget.initialLat, widget.initialLng),
                      width: 40,
                      height: 40,
                      child: const Icon(
                        Icons.add_location_alt,
                        color: Color(0xFF0284C7),
                        size: 36,
                      ),
                    ),
                  if (_pickedPoint != null)
                    Marker(
                      point: _pickedPoint!,
                      width: 44,
                      height: 44,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC143C),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 2)),
                          ],
                        ),
                        child: const Icon(Icons.close, color: Colors.white, size: 24),
                      ),
                    ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 12,
            left: 14,
            right: 14,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MapSearchBar(
                  pois: widget.pois,
                  hintText: 'Search place to pin (like Google Maps)...',
                  onSelectLocation: (lat, lng, _, __) {
                    _pickerMapCtrl.move(LatLng(lat, lng), 15);
                  },
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: _pickedPoint != null ? const Color(0xFF15803D) : const Color(0xFF0284C7),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _pickedPoint != null ? Icons.check_circle : Icons.touch_app,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _pickedPoint != null
                              ? 'Pinned: ${_pickedPoint!.latitude.toStringAsFixed(4)}, ${_pickedPoint!.longitude.toStringAsFixed(4)}'
                              : 'Tap anywhere on the map to pin this spot',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

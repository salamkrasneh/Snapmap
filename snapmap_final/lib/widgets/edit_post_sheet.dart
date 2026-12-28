import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../models/snapmap_models.dart';
import '../services/snapmap_service.dart';
import 'post_upload_sheet.dart';

/// Allows a post owner to edit the post's photos, caption, assigned POI, or POI location/details.
class EditPostScreen extends StatefulWidget {
  final PostItem post;
  final List<PointOfInterest> pois;
  final String userId;
  final VoidCallback onSaved;

  const EditPostScreen({
    super.key,
    required this.post,
    required this.pois,
    required this.userId,
    required this.onSaved,
  });

  @override
  State<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends State<EditPostScreen> {
  late TextEditingController _captionCtrl;
  late String _selectedPoiId;
  late List<String> _existingUrls;
  final List<XFile> _newFiles = [];
  bool _editPoiDetails = false;

  late TextEditingController _titleCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _descCtrl;
  String _category = 'nature';
  double _lat = 31.9539;
  double _lng = 35.9106;
  bool _canEditCurrentPoi = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _captionCtrl = TextEditingController(text: widget.post.caption);
    _selectedPoiId = widget.post.poiId;
    _existingUrls = List<String>.from(widget.post.photos);
    _titleCtrl = TextEditingController();
    _addressCtrl = TextEditingController();
    _descCtrl = TextEditingController();
    _loadPoiFields(_selectedPoiId);
  }

  void _loadPoiFields(String poiId) {
    final poi = widget.pois.where((p) => p.id == poiId).firstOrNull;
    if (poi != null) {
      _titleCtrl.text = poi.title;
      _addressCtrl.text = poi.address;
      _descCtrl.text = poi.description;
      _category = poi.category;
      _lat = poi.lat;
      _lng = poi.lng;
      _canEditCurrentPoi = poi.createdBy == widget.userId;
    } else {
      _canEditCurrentPoi = false;
    }
  }

  @override
  void dispose() {
    _captionCtrl.dispose();
    _titleCtrl.dispose();
    _addressCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _addFromGallery() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(imageQuality: 90);
    if (picked.isNotEmpty) setState(() => _newFiles.addAll(picked));
  }

  Future<void> _addFromCamera() async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 90);
    if (photo != null) setState(() => _newFiles.add(photo));
  }

  Future<void> _save() async {
    if (_existingUrls.isEmpty && _newFiles.isEmpty) {
      setState(() => _error = 'Post must have at least one photo.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_editPoiDetails && _canEditCurrentPoi) {
        if (_titleCtrl.text.trim().isEmpty) {
          throw Exception('Location name cannot be empty.');
        }
        await SnapmapService.updatePoi(
          poiId: _selectedPoiId,
          userId: widget.userId,
          title: _titleCtrl.text,
          description: _descCtrl.text,
          category: _category,
          address: _addressCtrl.text,
          lat: _lat,
          lng: _lng,
        );
      }

      List<String> finalUrls = List<String>.from(_existingUrls);
      if (_newFiles.isNotEmpty) {
        final uploaded = await SnapmapService.uploadFilesToStorage(widget.userId, _newFiles);
        finalUrls.addAll(uploaded.urls);
      }

      await SnapmapService.updatePost(
        postId: widget.post.id,
        userId: widget.userId,
        caption: _captionCtrl.text,
        poiId: _selectedPoiId,
        imageUrls: finalUrls,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
        widget.onSaved();
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalPhotos = _existingUrls.length + _newFiles.length;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text('Edit Post'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFECDD3)),
              ),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFBE123C), fontSize: 13)),
            ),
          Text('Photos ($totalPhotos)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          SizedBox(
            height: 92,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                ..._existingUrls.asMap().entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(entry.value, width: 86, height: 86, fit: BoxFit.cover),
                          ),
                          if (totalPhotos > 1)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: GestureDetector(
                                onTap: () => setState(() => _existingUrls.removeAt(entry.key)),
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: const Icon(Icons.close, size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                        ],
                      ),
                    )),
                ..._newFiles.asMap().entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: kIsWeb
                                ? Image.network(entry.value.path, width: 86, height: 86, fit: BoxFit.cover)
                                : Image.file(File(entry.value.path), width: 86, height: 86, fit: BoxFit.cover),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: GestureDetector(
                              onTap: () => setState(() => _newFiles.removeAt(entry.key)),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                child: const Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addFromGallery,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Add Gallery'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addFromCamera,
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('Take Photo'),
                ),
              ),
            ],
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
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: widget.pois.any((p) => p.id == _selectedPoiId) ? _selectedPoiId : null,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Location (POI)',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(),
            ),
            items: widget.pois
                .map((p) => DropdownMenuItem(value: p.id, child: Text('${p.title} (${p.category})')))
                .toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() {
                  _selectedPoiId = v;
                  _loadPoiFields(v);
                });
              }
            },
          ),
          if (_canEditCurrentPoi) ...[
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Edit Location Details & Pin', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              value: _editPoiDetails,
              activeThumbColor: const Color(0xFF0284C7),
              onChanged: (v) => setState(() => _editPoiDetails = v),
            ),
          ],
          if (_editPoiDetails && _canEditCurrentPoi)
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
                      const Text('Location Details', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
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
                  Text('Coordinates: ${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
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
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    items: kCategories.map((c) {
                      return DropdownMenuItem(value: c.id, child: Text(c.label));
                    }).toList(),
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
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Save Changes', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../models/snapmap_models.dart';
import '../services/snapmap_service.dart';
import 'auth_and_onboarding.dart';
import 'edit_post_sheet.dart';

class PoiDetailSheet extends StatefulWidget {
  final PointOfInterest poi;
  final String? currentUserId;
  final VoidCallback onUploadToPoi;

  const PoiDetailSheet({
    super.key,
    required this.poi,
    required this.currentUserId,
    required this.onUploadToPoi,
  });

  @override
  State<PoiDetailSheet> createState() => _PoiDetailSheetState();
}

class _PoiDetailSheetState extends State<PoiDetailSheet> {
  List<PostItem> _posts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await SnapmapService.fetchPostsForPoi(widget.poi.id);
      if (mounted) setState(() => _posts = data);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = getCategoryMeta(widget.poi.category);
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        title: Text(widget.poi.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        actions: [
          if (widget.currentUserId != widget.poi.createdBy)
            IconButton(
              icon: const Icon(Icons.flag_outlined, color: Color(0xFFE11D48)),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => ReportDialog(
                    targetType: 'poi',
                    targetId: widget.poi.id,
                    label: widget.poi.title,
                    userId: widget.currentUserId,
                  ),
                );
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                label: Text(cat.label, style: const TextStyle(color: Colors.white, fontSize: 12)),
                backgroundColor: cat.color,
              ),
              Text(
                '${widget.poi.lat.toStringAsFixed(4)}, ${widget.poi.lng.toStringAsFixed(4)}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ],
          ),
          if (widget.poi.address.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(widget.poi.address, style: const TextStyle(color: Color(0xFF475569))),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ABOUT THIS LOCATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                const SizedBox(height: 6),
                Text(
                  widget.poi.description.isEmpty ? 'No description provided yet.' : widget.poi.description,
                  style: const TextStyle(fontSize: 14, color: Color(0xFF334155)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Community Photos (${_posts.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                ),
                onPressed: widget.onUploadToPoi,
                icon: const Icon(Icons.upload, size: 16),
                label: const Text('Upload Photo'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else if (_posts.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: const Column(
                children: [
                  Icon(Icons.camera_alt_outlined, size: 36, color: Color(0xFFCBD5E1)),
                  SizedBox(height: 8),
                  Text('No photos uploaded at this spot yet.', style: TextStyle(color: Color(0xFF64748B))),
                ],
              ),
            )
          else
            ..._posts.map((post) => Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Image.network(post.imageUrl, height: 220, width: double.infinity, fit: BoxFit.cover),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (post.caption.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(post.caption, style: const TextStyle(fontSize: 14)),
                              ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('@${post.authorUsername ?? 'photographer'}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0284C7), fontSize: 12)),
                                if (widget.currentUserId == post.userId)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined, color: Color(0xFF0284C7), size: 20),
                                        onPressed: () async {
                                          final allPois = await SnapmapService.fetchPois();
                                          if (!context.mounted) return;
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) => EditPostScreen(
                                                post: post,
                                                pois: allPois,
                                                userId: widget.currentUserId!,
                                                onSaved: _load,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline, color: Color(0xFFE11D48), size: 20),
                                        onPressed: () async {
                                          await SnapmapService.deletePost(post.id, widget.currentUserId!);
                                          setState(() => _posts.removeWhere((p) => p.id == post.id));
                                        },
                                      ),
                                    ],
                                  )
                                else
                                  IconButton(
                                    icon: const Icon(Icons.flag_outlined, color: Color(0xFF94A3B8), size: 18),
                                    onPressed: () {
                                      showDialog(
                                        context: context,
                                        builder: (_) => ReportDialog(
                                          targetType: 'post',
                                          targetId: post.id,
                                          label: post.caption.isEmpty ? 'Photo' : post.caption,
                                          userId: widget.currentUserId,
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}

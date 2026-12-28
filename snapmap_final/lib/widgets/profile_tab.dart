import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/snapmap_models.dart';
import '../services/snapmap_service.dart';
import 'edit_post_sheet.dart';
import 'post_carousel.dart';

class ProfileTab extends StatefulWidget {
  final UserProfile? profile;
  final List<PointOfInterest> pois;
  final VoidCallback onOpenAuth;
  final VoidCallback onOpenUpload;
  final VoidCallback onProfileUpdated;
  final void Function(PointOfInterest poi) onSelectPoiOnMap;

  const ProfileTab({
    super.key,
    required this.profile,
    required this.pois,
    required this.onOpenAuth,
    required this.onOpenUpload,
    required this.onProfileUpdated,
    required this.onSelectPoiOnMap,
  });

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  List<PostItem> _posts = [];
  bool _loadingPosts = false;
  bool _editing = false;
  final _nameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncAndLoad();
  }

  @override
  void didUpdateWidget(covariant ProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldTotalPosts = oldWidget.pois.fold<int>(0, (s, p) => s + p.postCount);
    final newTotalPosts = widget.pois.fold<int>(0, (s, p) => s + p.postCount);
    if (oldWidget.profile?.id != widget.profile?.id ||
        oldWidget.pois.length != widget.pois.length ||
        oldTotalPosts != newTotalPosts) {
      _syncAndLoad();
    }
  }

  Future<void> _syncAndLoad() async {
    final p = widget.profile;
    if (p == null) {
      setState(() => _posts = []);
      return;
    }
    if (!_editing) {
      _nameCtrl.text = p.fullName;
      _bioCtrl.text = p.bio;
    }
    setState(() => _loadingPosts = true);
    try {
      final data = await SnapmapService.fetchPostsByUser(p.id);
      if (mounted) setState(() => _posts = data);
    } finally {
      if (mounted) setState(() => _loadingPosts = false);
    }
  }

  Future<void> _pickAvatar() async {
    final p = widget.profile;
    if (p == null) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    final Uint8List bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final path = '${p.id}/avatar-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await SnapmapService.client.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: 'image/$ext', upsert: true),
        );
    final url = SnapmapService.client.storage.from('avatars').getPublicUrl(path);
    await SnapmapService.client
        .from('profiles')
        .update({'avatar_url': url}).eq('id', p.id);
    widget.onProfileUpdated();
  }

  Future<void> _openModeration() async {
    final reports = await SnapmapService.fetchReports();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Moderation Reports', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (reports.isEmpty)
                const Text('No reports submitted.', style: TextStyle(color: Color(0xFF64748B)))
              else
                ...reports.map((r) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r.targetType.toUpperCase()} • ${r.status}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                            const SizedBox(height: 4),
                            Text(r.reason, style: const TextStyle(fontWeight: FontWeight.bold)),
                            if (r.details.isNotEmpty) Text(r.details, style: const TextStyle(fontSize: 12)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                                  onPressed: () async {
                                    await SnapmapService.updateReportStatus(r.id, 'reviewed');
                                    setSheetState(() {});
                                  },
                                  child: const Text('Mark Reviewed', style: TextStyle(fontSize: 12)),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: () async {
                                    await SnapmapService.updateReportStatus(r.id, 'dismissed');
                                    setSheetState(() {});
                                  },
                                  child: const Text('Dismiss', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    )),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.profile;
    if (user == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 36,
                backgroundColor: Color(0xFFE0F2FE),
                child: Icon(Icons.person_outline, size: 36, color: Color(0xFF0284C7)),
              ),
              const SizedBox(height: 16),
              const Text('Sign in to your Account', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text(
                'Guest users can browse and search POIs. Sign in or sign up to manage your profile and upload photos.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF475569)),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: widget.onOpenAuth,
                child: const Text('Sign In / Sign Up', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      );
    }

    final postedIds = _posts.map((p) => p.poiId).toSet();
    final visited = widget.pois
        .where((poi) => postedIds.contains(poi.id) || poi.createdBy == user.id)
        .toList();

    return RefreshIndicator(
      onRefresh: _syncAndLoad,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: _pickAvatar,
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 34,
                            backgroundColor: const Color(0xFFE0F2FE),
                            backgroundImage: user.avatarUrl.isNotEmpty
                                ? NetworkImage(user.avatarUrl)
                                : null,
                            child: user.avatarUrl.isEmpty
                                ? const Icon(Icons.person, size: 32, color: Color(0xFF0284C7))
                                : null,
                          ),
                          const Positioned(
                            right: 0,
                            bottom: 0,
                            child: CircleAvatar(
                              radius: 12,
                              backgroundColor: Color(0xFF0284C7),
                              child: Icon(Icons.camera_alt, size: 13, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.fullName.isEmpty ? '@${user.username}' : user.fullName,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          Text('@${user.username}', style: const TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w600)),
                          if (user.bio.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(user.bio, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        onPressed: widget.onOpenUpload,
                        icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                        label: const Text('Upload Post'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => setState(() => _editing = !_editing),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    if (isAdminEmail(user.email))
                      IconButton(
                        onPressed: _openModeration,
                        icon: const Icon(Icons.shield_outlined, color: Color(0xFF0284C7)),
                      ),
                    IconButton(
                      onPressed: () async {
                        await SnapmapService.client.auth.signOut();
                      },
                      icon: const Icon(Icons.logout, color: Color(0xFFE11D48)),
                    ),
                  ],
                ),
                if (_editing) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _bioCtrl,
                    decoration: const InputDecoration(labelText: 'Bio', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7), foregroundColor: Colors.white),
                      onPressed: () async {
                        await SnapmapService.client.from('profiles').update({
                          'full_name': _nameCtrl.text.trim(),
                          'bio': _bioCtrl.text.trim(),
                        }).eq('id', user.id);
                        if (!mounted) return;
                        setState(() => _editing = false);
                        widget.onProfileUpdated();
                      },
                      child: const Text('Save Changes'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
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
                Text('Places Visited (${visited.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (visited.isEmpty)
                  const Text('No places visited yet.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B)))
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: visited
                        .map((p) => ActionChip(
                              avatar: const Icon(Icons.location_on, size: 15, color: Color(0xFF0284C7)),
                              label: Text(p.title, style: const TextStyle(fontSize: 12)),
                              backgroundColor: const Color(0xFFF0F9FF),
                              onPressed: () => widget.onSelectPoiOnMap(p),
                            ))
                        .toList(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text('My Posts (${_posts.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (_loadingPosts)
            const Center(child: CircularProgressIndicator())
          else if (_posts.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: const Center(child: Text('No photos uploaded yet.', style: TextStyle(color: Color(0xFF64748B)))),
            )
          else
            ..._posts.map((post) => Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PostPhotoCarousel(imageUrls: post.photos, height: 200),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(post.poiTitle ?? 'Point of Interest',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                            if (post.caption.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(post.caption),
                              ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => EditPostScreen(
                                          post: post,
                                          pois: widget.pois,
                                          userId: user.id,
                                          onSaved: () {
                                            _syncAndLoad();
                                            widget.onProfileUpdated();
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF0284C7)),
                                  label: const Text('Edit', style: TextStyle(color: Color(0xFF0284C7), fontSize: 12)),
                                ),
                                TextButton.icon(
                                  onPressed: () async {
                                    await SnapmapService.deletePost(post.id, user.id);
                                    setState(() => _posts.removeWhere((x) => x.id == post.id));
                                    widget.onProfileUpdated();
                                  },
                                  icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFE11D48)),
                                  label: const Text('Delete', style: TextStyle(color: Color(0xFFE11D48), fontSize: 12)),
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

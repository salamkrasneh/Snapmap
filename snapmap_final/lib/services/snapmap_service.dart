import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/snapmap_models.dart';

const String kSupabaseUrl = 'https://doqzoiocipdpzysidnem.supabase.co';
const String kSupabaseAnonKey =
    'sb_publishable_AAKRdPZPHoImedLu0016SA_lN_lRf9I';

const Set<String> kAdminEmails = {
  'sdkrasneh22@cit.just.edu.jo',
  'salamkarasneh@gmail.com',
};

bool isAdminEmail(String? email) {
  if (email == null) return false;
  return kAdminEmails.contains(email.trim().toLowerCase());
}

class SnapmapService {
  static SupabaseClient get client => Supabase.instance.client;

  static Future<List<PointOfInterest>> fetchPois({
    String search = '',
    String category = 'all',
    double? userLat,
    double? userLng,
  }) async {
    final bool hasLocation = userLat != null && userLng != null;
    List<dynamic> rawRows;

    if (search.trim().isNotEmpty || (category.isNotEmpty && category != 'all')) {
      rawRows = await client.rpc('search_pois_by_title', params: {
        'search_query': search.trim(),
        'filter_category': category == 'all' ? null : category,
      });
    } else if (hasLocation) {
      rawRows = await client.rpc('nearby_pois', params: {
        'user_lat': userLat,
        'user_lng': userLng,
        'radius_meters': 100000,
      });
      if (rawRows.isEmpty) {
        rawRows = await client.rpc('get_pois_with_coords');
      }
    } else {
      rawRows = await client.rpc('get_pois_with_coords');
    }

    var pois = rawRows
        .map((r) => PointOfInterest.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();

    if (pois.isNotEmpty) {
      final poiIds = pois.map((p) => p.id).toList();
      final recentData = await client
          .from('posts')
          .select('id, poi_id, user_id, image_url, image_urls, caption, created_at, profiles(username)')
          .inFilter('poi_id', poiIds)
          .order('created_at', ascending: false)
          .limit(1000);

      final Map<String, List<PostItem>> byPoi = {};
      for (final row in recentData) {
        final item = PostItem.fromMap(Map<String, dynamic>.from(row));
        final list = byPoi.putIfAbsent(item.poiId, () => []);
        if (list.length < 3) list.add(item);
      }

      pois = pois
          .map((p) => p.copyWith(recentPosts: byPoi[p.id] ?? const []))
          .toList();
    }

    if (hasLocation) {
      pois = pois
          .map((p) => p.copyWith(
                distanceMeters: p.distanceMeters ??
                    calculateDistanceMeters(userLat, userLng, p.lat, p.lng),
              ))
          .toList()
        ..sort((a, b) =>
            (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0));
    }

    return pois;
  }

  static Future<List<PostItem>> fetchPostsForPoi(String poiId) async {
    final data = await client
        .from('posts')
        .select('id, poi_id, user_id, image_url, image_urls, caption, created_at, profiles(username)')
        .eq('poi_id', poiId)
        .order('created_at', ascending: false);

    return data
        .map((r) => PostItem.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  static Future<List<PostItem>> fetchPostsByUser(String userId) async {
    final data = await client
        .from('posts')
        .select('id, poi_id, user_id, image_url, image_urls, caption, created_at, pois(title)')
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    return data
        .map((r) => PostItem.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  static Future<PostItem?> findUserPostAtPoi(String userId, String poiId) async {
    final data = await client
        .from('posts')
        .select('id, poi_id, user_id, image_url, image_urls, caption, created_at, pois(title)')
        .eq('user_id', userId)
        .eq('poi_id', poiId)
        .order('created_at', ascending: false)
        .limit(1);
    if (data.isEmpty) return null;
    return PostItem.fromMap(Map<String, dynamic>.from(data.first));
  }

  static Future<PointOfInterest> createPoi({
    required String title,
    required String description,
    required String category,
    required String address,
    required double lat,
    required double lng,
    required String userId,
  }) async {
    final wkt = 'POINT($lng $lat)';
    final data = await client
        .from('pois')
        .insert({
          'title': title.trim(),
          'description': description.trim(),
          'category': category,
          'address': address.trim(),
          'location': wkt,
          'created_by': userId,
        })
        .select('id, title, description, category, address, created_by')
        .single();

    return PointOfInterest(
      id: data['id'] as String,
      title: (data['title'] as String?) ?? title,
      description: (data['description'] as String?) ?? description,
      category: (data['category'] as String?) ?? category,
      address: (data['address'] as String?) ?? address,
      lat: lat,
      lng: lng,
      createdBy: data['created_by'] as String?,
      postCount: 0,
    );
  }

  static Future<({List<String> urls, int totalBytes})> uploadFilesToStorage(
    String userId,
    List<XFile> files,
  ) async {
    final List<String> urls = [];
    int totalBytes = 0;
    for (final file in files) {
      final Uint8List bytes = await file.readAsBytes();
      totalBytes += bytes.length;
      final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
      final path = '$userId/${DateTime.now().millisecondsSinceEpoch}-${file.name.hashCode}.$ext';

      await client.storage.from('poi-photos').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: 'image/$ext', upsert: false),
          );

      urls.add(client.storage.from('poi-photos').getPublicUrl(path));
    }
    return (urls: urls, totalBytes: totalBytes);
  }

  static Future<void> uploadPostPhotos({
    required String poiId,
    required String userId,
    required List<XFile> files,
    required String caption,
  }) async {
    final uploaded = await uploadFilesToStorage(userId, files);
    if (uploaded.urls.isEmpty) return;

    await client.from('posts').insert({
      'poi_id': poiId,
      'user_id': userId,
      'image_url': uploaded.urls.first,
      'image_urls': uploaded.urls,
      'caption': caption.trim(),
      'file_size_bytes': uploaded.totalBytes,
    });
  }

  static Future<void> appendPhotosToPost({
    required PostItem existingPost,
    required String userId,
    required List<XFile> newFiles,
    String? newCaption,
  }) async {
    final uploaded = await uploadFilesToStorage(userId, newFiles);
    final merged = [...existingPost.photos, ...uploaded.urls];
    final captionToSave = (newCaption != null && newCaption.trim().isNotEmpty)
        ? newCaption.trim()
        : existingPost.caption;

    await client
        .from('posts')
        .update({
          'image_url': merged.first,
          'image_urls': merged,
          'caption': captionToSave,
        })
        .eq('id', existingPost.id)
        .eq('user_id', userId);
  }

  static Future<void> deletePost(String postId, String userId) async {
    await client
        .from('posts')
        .delete()
        .eq('id', postId)
        .eq('user_id', userId);
  }

  static Future<void> updatePost({
    required String postId,
    required String userId,
    required String caption,
    required String poiId,
    List<String>? imageUrls,
  }) async {
    final payload = <String, dynamic>{
      'caption': caption.trim(),
      'poi_id': poiId,
    };
    if (imageUrls != null && imageUrls.isNotEmpty) {
      payload['image_url'] = imageUrls.first;
      payload['image_urls'] = imageUrls;
    }
    await client
        .from('posts')
        .update(payload)
        .eq('id', postId)
        .eq('user_id', userId);
  }

  static Future<void> updatePoi({
    required String poiId,
    required String userId,
    required String title,
    required String description,
    required String category,
    required String address,
    required double lat,
    required double lng,
  }) async {
    final wkt = 'POINT($lng $lat)';
    await client
        .from('pois')
        .update({
          'title': title.trim(),
          'description': description.trim(),
          'category': category,
          'address': address.trim(),
          'location': wkt,
        })
        .eq('id', poiId)
        .eq('created_by', userId);
  }

  /// Searches real-world places via OpenStreetMap Nominatim (like Google Maps).
  static Future<List<Map<String, dynamic>>> searchPlacesOnline(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': trimmed,
      'format': 'json',
      'limit': '6',
      'addressdetails': '1',
    });
    final httpClient = HttpClient();
    try {
      final request = await httpClient.getUrl(uri);
      request.headers.set('User-Agent', 'SnapmapApp/1.0 (com.teamx.snapmap)');
      request.headers.set('Accept', 'application/json');
      final response = await request.close();
      if (response.statusCode != 200) return [];
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! List) return [];
      return decoded.map<Map<String, dynamic>>((item) {
        final m = Map<String, dynamic>.from(item as Map);
        final display = (m['display_name'] as String?) ?? trimmed;
        final shortName = (m['name'] as String?)?.isNotEmpty == true
            ? m['name'] as String
            : display.split(',').first.trim();
        return {
          'name': shortName,
          'displayName': display,
          'lat': double.tryParse('${m['lat']}') ?? 31.9539,
          'lng': double.tryParse('${m['lon']}') ?? 35.9106,
        };
      }).toList();
    } catch (_) {
      return [];
    } finally {
      httpClient.close();
    }
  }

  static Future<void> submitReport({
    required String targetType,
    required String targetId,
    required String reason,
    required String details,
    String? reportedBy,
  }) async {
    await client.from('reports').insert({
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason,
      'details': details.trim(),
      'reported_by': reportedBy,
    });
  }

  static Future<List<ContentReport>> fetchReports() async {
    final data = await client
        .from('reports')
        .select('*')
        .order('created_at', ascending: false);
    return data
        .map((r) => ContentReport.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  static Future<void> updateReportStatus(String id, String status) async {
    await client.from('reports').update({'status': status}).eq('id', id);
  }
}

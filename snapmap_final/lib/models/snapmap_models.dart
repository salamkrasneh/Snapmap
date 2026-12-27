import 'dart:math';
import 'package:flutter/material.dart';

class CategoryOption {
  final String id;
  final String label;
  final Color color;

  const CategoryOption({
    required this.id,
    required this.label,
    required this.color,
  });
}

const List<CategoryOption> kCategories = [
  CategoryOption(id: 'nature', label: 'Nature & Landscapes', color: Color(0xFF15803D)),
  CategoryOption(id: 'architecture', label: 'Architecture', color: Color(0xFFC8A97E)),
  CategoryOption(id: 'street', label: 'Street Photography', color: Color(0xFFB026FF)),
  CategoryOption(id: 'sunset', label: 'Sunset & Golden Hour', color: Color(0xFFF97316)),
  CategoryOption(id: 'cafe', label: 'Aesthetics', color: Color(0xFF8B4513)),
  CategoryOption(id: 'landmark', label: 'Landmarks', color: Color(0xFFDC143C)),
  CategoryOption(id: 'urban', label: 'Urban', color: Color(0xFF1E3A8A)),
  CategoryOption(id: 'other', label: 'Other', color: Color(0xFF64748B)),
];

CategoryOption getCategoryMeta(String id) {
  return kCategories.firstWhere(
    (c) => c.id == id,
    orElse: () => kCategories.last,
  );
}

const double kDefaultLat = 31.9539;
const double kDefaultLng = 35.9106;

double calculateDistanceMeters(double lat1, double lng1, double lat2, double lng2) {
  const double earthRadius = 6371000;
  double toRad(double deg) => deg * pi / 180.0;
  final dLat = toRad(lat2 - lat1);
  final dLng = toRad(lng2 - lng1);
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(toRad(lat1)) * cos(toRad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  final c = 2 * atan2(sqrt(a), sqrt(1 - a));
  return earthRadius * c;
}

String formatDistance(double? meters) {
  if (meters == null) return '';
  if (meters < 1000) return '${meters.round()} m away';
  return '${(meters / 1000).toStringAsFixed(1)} km away';
}

class UserProfile {
  final String id;
  final String? email;
  final String username;
  final String fullName;
  final String bio;
  final String avatarUrl;
  final bool onboarded;

  const UserProfile({
    required this.id,
    this.email,
    required this.username,
    required this.fullName,
    required this.bio,
    required this.avatarUrl,
    required this.onboarded,
  });

  factory UserProfile.fromMap(Map<String, dynamic> map, {String? email}) {
    return UserProfile(
      id: map['id'] as String,
      email: email,
      username: (map['username'] as String?) ?? 'photographer',
      fullName: (map['full_name'] as String?) ?? '',
      bio: (map['bio'] as String?) ?? '',
      avatarUrl: (map['avatar_url'] as String?) ?? '',
      onboarded: (map['onboarded'] as bool?) ?? false,
    );
  }
}

class PostItem {
  final String id;
  final String poiId;
  final String userId;
  final String imageUrl;
  final List<String> imageUrls;
  final String caption;
  final String createdAt;
  final String? authorUsername;
  final String? poiTitle;

  const PostItem({
    required this.id,
    required this.poiId,
    required this.userId,
    required this.imageUrl,
    this.imageUrls = const [],
    required this.caption,
    required this.createdAt,
    this.authorUsername,
    this.poiTitle,
  });

  List<String> get photos => imageUrls.isNotEmpty ? imageUrls : [imageUrl];

  factory PostItem.fromMap(Map<String, dynamic> map) {
    final profiles = map['profiles'];
    final pois = map['pois'];
    String? username;
    if (profiles is Map<String, dynamic>) {
      username = profiles['username'] as String?;
    }
    String? poiName;
    if (pois is Map<String, dynamic>) {
      poiName = pois['title'] as String?;
    }
    final primaryUrl = (map['image_url'] as String?) ?? '';
    final rawUrls = map['image_urls'];
    final parsedUrls = rawUrls is List
        ? rawUrls.map((e) => e.toString()).where((u) => u.isNotEmpty).toList()
        : <String>[];
    if (parsedUrls.isEmpty && primaryUrl.isNotEmpty) {
      parsedUrls.add(primaryUrl);
    }
    return PostItem(
      id: map['id'] as String,
      poiId: map['poi_id'] as String,
      userId: map['user_id'] as String,
      imageUrl: primaryUrl.isNotEmpty ? primaryUrl : (parsedUrls.isNotEmpty ? parsedUrls.first : ''),
      imageUrls: parsedUrls,
      caption: (map['caption'] as String?) ?? '',
      createdAt: (map['created_at'] as String?) ?? '',
      authorUsername: username,
      poiTitle: poiName,
    );
  }
}

class PointOfInterest {
  final String id;
  final String title;
  final String description;
  final String category;
  final String address;
  final double lat;
  final double lng;
  final String? createdBy;
  final int postCount;
  final double? distanceMeters;
  final List<PostItem> recentPosts;

  const PointOfInterest({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.address,
    required this.lat,
    required this.lng,
    this.createdBy,
    required this.postCount,
    this.distanceMeters,
    this.recentPosts = const [],
  });

  PointOfInterest copyWith({
    double? distanceMeters,
    List<PostItem>? recentPosts,
  }) {
    return PointOfInterest(
      id: id,
      title: title,
      description: description,
      category: category,
      address: address,
      lat: lat,
      lng: lng,
      createdBy: createdBy,
      postCount: postCount,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      recentPosts: recentPosts ?? this.recentPosts,
    );
  }

  factory PointOfInterest.fromMap(Map<String, dynamic> map) {
    return PointOfInterest(
      id: map['id'] as String,
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      category: (map['category'] as String?) ?? 'other',
      address: (map['address'] as String?) ?? '',
      lat: (map['lat'] as num).toDouble(),
      lng: (map['lng'] as num).toDouble(),
      createdBy: map['created_by'] as String?,
      postCount: (map['post_count'] as num?)?.toInt() ?? 0,
      distanceMeters: (map['distance_meters'] as num?)?.toDouble(),
    );
  }
}

class ContentReport {
  final String id;
  final String targetType;
  final String targetId;
  final String reason;
  final String details;
  final String status;

  const ContentReport({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.reason,
    required this.details,
    required this.status,
  });

  factory ContentReport.fromMap(Map<String, dynamic> map) {
    return ContentReport(
      id: map['id'] as String,
      targetType: (map['target_type'] as String?) ?? 'poi',
      targetId: (map['target_id'] as String?) ?? '',
      reason: (map['reason'] as String?) ?? '',
      details: (map['details'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
    );
  }
}

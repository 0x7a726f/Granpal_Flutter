/// Point-in-time GPS location snapshot for an older adult (E1, E5, C1, C2, C5).
class LocationSnapshot {
  const LocationSnapshot({
    required this.label,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
  });

  /// Human-readable place summary (e.g. "Near Syntagma, Athens").
  final String label;

  /// WGS-84 latitude in degrees.
  final double latitude;

  /// WGS-84 longitude in degrees.
  final double longitude;

  /// Timestamp when this fix was recorded.
  final DateTime updatedAt;

  LocationSnapshot copyWith({
    String? label,
    double? latitude,
    double? longitude,
    DateTime? updatedAt,
  }) {
    return LocationSnapshot(
      label: label ?? this.label,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Formats relative freshness like "Updated 2 min ago" / "Just now".
  String relativeUpdatedLabel({DateTime? referenceTime}) {
    final now = referenceTime ?? DateTime.now();
    final diff = now.difference(updatedAt);
    if (diff.inSeconds < 60) return 'Updated just now';
    if (diff.inMinutes < 60) return 'Updated ${diff.inMinutes} min ago';
    if (diff.inHours < 24) return 'Updated ${diff.inHours} hr ago';
    return 'Updated ${diff.inDays} d ago';
  }

  Map<String, Object?> toMap() => {
    'location_label': label,
    'latitude': latitude,
    'longitude': longitude,
    'location_updated_at': updatedAt.toIso8601String(),
  };

  factory LocationSnapshot.fromMap(Map<String, Object?> map) {
    return LocationSnapshot(
      label: map['location_label']! as String,
      latitude: (map['latitude']! as num).toDouble(),
      longitude: (map['longitude']! as num).toDouble(),
      updatedAt: DateTime.parse(map['location_updated_at']! as String),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocationSnapshot &&
          label == other.label &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(label, latitude, longitude, updatedAt);

  @override
  String toString() =>
      'LocationSnapshot($label, $latitude, $longitude, $updatedAt)';
}

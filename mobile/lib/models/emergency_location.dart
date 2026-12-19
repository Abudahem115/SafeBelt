class EmergencyLocation {
  final bool available;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final DateTime timestamp;
  final String source; // 'fresh', 'lastKnown', 'unavailable'

  const EmergencyLocation({
    required this.available,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    required this.timestamp,
    required this.source,
  });

  factory EmergencyLocation.unavailable() {
    return EmergencyLocation(
      available: false,
      timestamp: DateTime.now().toUtc(),
      source: 'unavailable',
    );
  }

  Map<String, dynamic> toJson() => {
        'available': available,
        'latitude': latitude,
        'longitude': longitude,
        'accuracyMeters': accuracyMeters,
        'timestamp': timestamp.toIso8601String(),
        'source': source,
      };

  factory EmergencyLocation.fromJson(Map<String, dynamic> json) {
    return EmergencyLocation(
      available: json['available'] as bool? ?? false,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      accuracyMeters: (json['accuracyMeters'] as num?)?.toDouble(),
      timestamp: DateTime.parse(json['timestamp'] as String),
      source: json['source'] as String? ?? 'unavailable',
    );
  }
}

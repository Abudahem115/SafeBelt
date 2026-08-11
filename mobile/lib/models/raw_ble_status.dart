class RawBleStatus {
  final String rawStatus;
  final DateTime receivedAt;

  const RawBleStatus({
    required this.rawStatus,
    required this.receivedAt,
  });

  Map<String, dynamic> toJson() => {
        'rawStatus': rawStatus,
        'receivedAt': receivedAt.toIso8601String(),
      };

  factory RawBleStatus.fromJson(Map<String, dynamic> json) {
    return RawBleStatus(
      rawStatus: json['rawStatus'] as String,
      receivedAt: DateTime.parse(json['receivedAt'] as String),
    );
  }
}

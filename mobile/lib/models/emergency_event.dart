import '../core/enums/emergency_type.dart';
import '../core/utils/hex_utils.dart';

class EmergencyEvent {
  final String eventId;
  final EmergencyType type;
  final int batteryPercentage;
  final DateTime receivedAt;
  final String rawPacket;

  const EmergencyEvent({
    required this.eventId,
    required this.type,
    required this.batteryPercentage,
    required this.receivedAt,
    required this.rawPacket,
  });

  /// Strongly-typed parser for ESP32 BLE Alert packets.
  /// Packet format: `E,EVENT_ID,TYPE,BATTERY_PERCENT`
  /// Example: `E,00000002,2,84`
  static EmergencyEvent? tryParse(String rawPacket, {DateTime? receivedAt}) {
    try {
      final trimmed = rawPacket.trim();
      if (trimmed.isEmpty) return null;

      final parts = trimmed.split(',');
      if (parts.length != 4) return null;

      if (parts[0] != 'E') return null;

      final eventId = parts[1].trim();
      if (!HexUtils.isValidEightCharHex(eventId)) return null;

      final typeCode = int.tryParse(parts[2].trim());
      if (typeCode == null) return null;

      final emergencyType = EmergencyType.fromCode(typeCode);
      if (emergencyType == null) return null;

      final battery = int.tryParse(parts[3].trim());
      if (battery == null || battery < 0 || battery > 100) return null;

      return EmergencyEvent(
        eventId: eventId.toUpperCase(),
        type: emergencyType,
        batteryPercentage: battery,
        receivedAt: receivedAt ?? DateTime.now().toUtc(),
        rawPacket: trimmed,
      );
    } catch (_) {
      return null;
    }
  }

  /// Formats the exact BLE ACK string to send back to the ESP32 ACK characteristic.
  /// Format: `A,EVENT_ID`
  /// Example: `A,00000002`
  String toAckString() {
    return 'A,$eventId';
  }

  Map<String, dynamic> toJson() => {
        'eventId': eventId,
        'type': type.wireName,
        'batteryPercentage': batteryPercentage,
        'receivedAt': receivedAt.toIso8601String(),
        'rawPacket': rawPacket,
      };

  factory EmergencyEvent.fromJson(Map<String, dynamic> json) {
    return EmergencyEvent(
      eventId: json['eventId'] as String,
      type: EmergencyType.fromWireName(json['type'] as String) ?? EmergencyType.sos,
      batteryPercentage: json['batteryPercentage'] as int,
      receivedAt: DateTime.parse(json['receivedAt'] as String),
      rawPacket: json['rawPacket'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EmergencyEvent &&
          runtimeType == other.runtimeType &&
          eventId == other.eventId;

  @override
  int get hashCode => eventId.hashCode;
}

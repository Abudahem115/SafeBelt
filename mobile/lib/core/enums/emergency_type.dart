enum EmergencyType {
  fall(1, 'FALL', 'ตรวจพบการหกล้ม'),
  sos(2, 'SOS', 'ขอความช่วยเหลือ SOS');

  final int code;
  final String wireName;
  final String label;

  const EmergencyType(this.code, this.wireName, this.label);

  static EmergencyType? fromCode(int code) {
    for (final type in EmergencyType.values) {
      if (type.code == code) return type;
    }
    return null;
  }

  static EmergencyType? fromWireName(String name) {
    for (final type in EmergencyType.values) {
      if (type.wireName == name.toUpperCase()) return type;
    }
    return null;
  }
}

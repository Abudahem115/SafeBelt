class BleConstants {
  static const String targetDeviceName = 'SafeBelt_System';

  // Custom SafeBelt Service UUID
  static const String serviceUuid = '7f4b0001-1c7a-4f6a-9b2d-6f9b8a21c001';

  // Alert Characteristic UUID (ESP32 -> Phone: READ, NOTIFY)
  static const String alertCharUuid = '7f4b0002-1c7a-4f6a-9b2d-6f9b8a21c001';

  // ACK Characteristic UUID (Phone -> ESP32: WRITE)
  static const String ackCharUuid = '7f4b0003-1c7a-4f6a-9b2d-6f9b8a21c001';

  // Status Characteristic UUID (ESP32 -> Phone: READ, NOTIFY)
  static const String statusCharUuid = '7f4b0004-1c7a-4f6a-9b2d-6f9b8a21c001';

  // Standard Battery Service UUID
  static const String batteryServiceUuid = '180f';

  // Battery Level Characteristic UUID
  static const String batteryLevelCharUuid = '2a19';
}

enum BleConnectionState {
  disconnected('ตัดการเชื่อมต่อ'),
  connecting('กำลังเชื่อมต่อ...'),
  connected('เชื่อมต่อแล้ว'),
  bluetoothOff('ปิดบลูทูธอยู่'),
  permissionRequired('จำเป็นต้องได้รับอนุญาต'),
  notFound('ไม่พบ SafeBelt');

  final String label;
  const BleConnectionState(this.label);
}

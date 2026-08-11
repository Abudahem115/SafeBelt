enum BleConnectionState {
  disconnected('Disconnected'),
  connecting('Connecting...'),
  connected('Connected'),
  bluetoothOff('Bluetooth Disabled'),
  permissionRequired('Permission Required'),
  notFound('SafeBelt Not Found');

  final String label;
  const BleConnectionState(this.label);
}

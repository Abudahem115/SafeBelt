enum EmergencyState {
  received('Received'),
  locationAcquiring('Acquiring GPS Location...'),
  readyToUpload('Ready to Send'),
  uploading('Sending Emergency to Backend...'),
  waitingNetwork('Waiting for Internet Connection...'),
  backendAccepted('Emergency Delivered to Backend'),
  waitingBleAck('Waiting to ACK SafeBelt...'),
  acked('Completed & Acknowledged'),
  failed('Delivery Failed');

  final String label;
  const EmergencyState(this.label);
}

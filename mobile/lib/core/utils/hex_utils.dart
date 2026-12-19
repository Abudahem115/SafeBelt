class HexUtils {
  static final RegExp _eightCharHexRegex = RegExp(r'^[0-9A-Fa-f]{8}$');

  static bool isValidEightCharHex(String input) {
    return _eightCharHexRegex.hasMatch(input);
  }

  static String redactCoordinates(double lat, double lng) {
    final latStr = lat.toStringAsFixed(5);
    final lngStr = lng.toStringAsFixed(5);

    final redactedLat = latStr.length > 4 ? '${latStr.substring(0, 4)}***' : '***';
    final redactedLng = lngStr.length > 5 ? '${lngStr.substring(0, 5)}***' : '***';

    return '$redactedLat, $redactedLng';
  }
}

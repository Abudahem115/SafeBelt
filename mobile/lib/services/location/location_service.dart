import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../models/emergency_location.dart';

class LocationService {
  Future<bool> checkLocationPermission() async {
    final status = await Permission.locationWhenInUse.status;
    return status.isGranted;
  }

  Future<bool> requestLocationPermission() async {
    final status = await Permission.locationWhenInUse.request();
    return status.isGranted;
  }

  Future<EmergencyLocation> acquireEmergencyLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return await _fallbackToLastKnownOrUnavailable();
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
          return await _fallbackToLastKnownOrUnavailable();
        }
      }

      // Try acquiring fresh location with 8 second timeout
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      ).timeout(
        const Duration(seconds: 8),
        onTimeout: () => throw TimeoutException('Location acquisition timed out'),
      );

      return EmergencyLocation(
        available: true,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        timestamp: position.timestamp,
        source: 'fresh',
      );
    } catch (_) {
      return await _fallbackToLastKnownOrUnavailable();
    }
  }

  Future<EmergencyLocation> _fallbackToLastKnownOrUnavailable() async {
    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        return EmergencyLocation(
          available: true,
          latitude: lastKnown.latitude,
          longitude: lastKnown.longitude,
          accuracyMeters: lastKnown.accuracy,
          timestamp: lastKnown.timestamp,
          source: 'lastKnown',
        );
      }
    } catch (_) {}

    return EmergencyLocation.unavailable();
  }
}

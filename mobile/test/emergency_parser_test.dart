import 'package:flutter_test/flutter_test.dart';
import 'package:safebelt/core/enums/emergency_type.dart';
import 'package:safebelt/models/emergency_event.dart';

void main() {
  group('EmergencyEvent BLE Parser Tests', () {
    test('parses valid Manual SOS packet correctly', () {
      const raw = 'E,00000002,2,84';
      final event = EmergencyEvent.tryParse(raw);

      expect(event, isNotNull);
      expect(event!.eventId, equals('00000002'));
      expect(event.type, equals(EmergencyType.sos));
      expect(event.batteryPercentage, equals(84));
      expect(event.toAckString(), equals('A,00000002'));
    });

    test('parses valid Fall Confirmed packet correctly', () {
      const raw = 'E,00000003,1,70';
      final event = EmergencyEvent.tryParse(raw);

      expect(event, isNotNull);
      expect(event!.eventId, equals('00000003'));
      expect(event.type, equals(EmergencyType.fall));
      expect(event.batteryPercentage, equals(70));
      expect(event.toAckString(), equals('A,00000003'));
    });

    test('rejects packet with invalid event ID length or format', () {
      expect(EmergencyEvent.tryParse('E,2,2,84'), isNull);
      expect(EmergencyEvent.tryParse('E,0000000Z,2,84'), isNull);
      expect(EmergencyEvent.tryParse('E,123456789,2,84'), isNull);
    });

    test('rejects packet with invalid prefix', () {
      expect(EmergencyEvent.tryParse('BAD,00000002,2,84'), isNull);
      expect(EmergencyEvent.tryParse('A,00000002,2,84'), isNull);
    });

    test('rejects packet with invalid emergency type code', () {
      expect(EmergencyEvent.tryParse('E,00000002,9,84'), isNull);
      expect(EmergencyEvent.tryParse('E,00000002,0,84'), isNull);
    });

    test('rejects packet with battery percentage out of 0-100 range', () {
      expect(EmergencyEvent.tryParse('E,00000002,2,120'), isNull);
      expect(EmergencyEvent.tryParse('E,00000002,2,-5'), isNull);
    });

    test('rejects empty input or incomplete fields', () {
      expect(EmergencyEvent.tryParse(''), isNull);
      expect(EmergencyEvent.tryParse('  '), isNull);
      expect(EmergencyEvent.tryParse('E,00000002,2'), isNull);
    });

    test('generates correct ACK string A,<EVENT_ID>', () {
      const raw = 'E,000000AA,1,80';
      final event = EmergencyEvent.tryParse(raw);
      expect(event, isNotNull);
      expect(event!.toAckString(), equals('A,000000AA'));
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:gadidost_core/features/requests/driver_request_models.dart';
import 'package:gadidost_driver_broker/features/driver/data/driver_trip_handoff_utils.dart';

void main() {
  group('DriverRequestPage', () {
    test(
      'parses React driver request response as swipeable new travel item',
      () {
        final page = DriverRequestPage.fromJson({
          'success': true,
          'message': 'Driver requests fetched',
          'data': {
            'requests': [
              {
                'id': '024d04e3-b6ae-44df-a232-91465200e83f',
                'bookingId': '22473ff6-fbe2-465a-a35e-d1bef506cd64',
                'bookingNumber': 'BKG-202609-046',
                'clientName': 'Devang Sonawane',
                'clientPhone': null,
                'driverId': '679801de-5bdd-4a6f-a637-6443da951cc2',
                'driverName': 'driver test',
                'driverPhone': '9555023235',
                'brokerId': 'a8d69bf6-b59c-4c9e-98bf-d07c80b62cc2',
                'brokerName': 'Test Broker',
                'brokerPhone': '9000000003',
                'truckId': '8a6f0b2c-8d59-4762-803d-f7edffa701a7',
                'truckReg': 'MH-14-CD-5678',
                'truckType': 'Large Truck',
                'truckCategory': 'large',
                'pickup': 'metro station, Kandivali West, Mumbai',
                'drop': 'Kamaraj Nagar, Kandivali West, Mumbai',
                'weight': '1.00 tons',
                'amount': '1339.80',
                'status': 'pending',
                'jobRequestId': null,
                'driverTimedOut': false,
                'pendingConfirmationBy': null,
                'offerHistory': [
                  {
                    'at': '2026-09-10T11:15:27.819Z',
                    'by': 'client',
                    'note': null,
                    'amount': '1339.80',
                  },
                ],
                'createdAt': '2026-09-10T11:15:27.819Z',
                'updatedAt': '2026-09-10T11:15:27.819Z',
              },
            ],
          },
        });

        expect(page.requests, hasLength(1));

        final request = page.requests.single;
        expect(request.displayRef, 'BKG-202609-046');
        expect(request.amount, 1339.80);
        expect(request.pickup, contains('Kandivali'));
        expect(request.drop, contains('Kandivali'));
        expect(request.status, 'pending');
        expect(request.driverTimedOut, isFalse);
        expect(request.isVisibleInNewTravel, isTrue);
        expect(request.canNegotiate, isTrue);
      },
    );

    test('does not mark string false timeout values as timed out', () {
      final request = DriverRequestItem.fromMap({
        'id': 'request-id',
        'status': 'pending',
        'driverTimedOut': 'false',
      });

      expect(request.driverTimedOut, isFalse);
      expect(request.canNegotiate, isTrue);
    });

    test('broker-assigned requests are visible but not negotiable', () {
      final request = DriverRequestItem.fromMap({
        'id': 'request-id',
        'status': 'pending',
        'jobRequestId': 'job-request-id',
        'driverTimedOut': false,
      });

      expect(request.noNegotiation, isTrue);
      expect(request.isAdminAssigned, isFalse);
      expect(request.isVisibleInNewTravel, isTrue);
      expect(request.canNegotiate, isFalse);
    });

    test('admin-assigned requests are locked via noNegotiation', () {
      final request = DriverRequestItem.fromMap({
        'id': 'request-id',
        'status': 'pending',
        'isAdminAssigned': true,
        'noNegotiation': true,
      });

      expect(request.jobRequestId, isEmpty);
      expect(request.isAdminAssigned, isTrue);
      expect(request.noNegotiation, isTrue);
      expect(request.canNegotiate, isFalse);
    });

    test('explicit noNegotiation=false keeps negotiable rows open', () {
      final request = DriverRequestItem.fromMap({
        'id': 'request-id',
        'status': 'pending',
        'noNegotiation': false,
      });

      expect(request.noNegotiation, isFalse);
      expect(request.canNegotiate, isTrue);
    });

    test(
      'broker-assigned notification prefers driver request id for actions',
      () {
        final request = DriverRequestItem.fromMap({
          'request_id': 'job-request-id',
          'driver_request_id': 'driver-request-id',
          'status': 'pending',
          'job_request_id': 'job-request-id',
        });

        expect(request.id, 'driver-request-id');
        expect(request.jobRequestId, 'job-request-id');
        expect(request.noNegotiation, isTrue);
      },
    );
  });

  group('driver request socket payload matching', () {
    test('unwraps nested driverRequest payloads from live updates', () {
      final payload = {
        'data': {
          'driverRequest': {
            'id': 'driver-request-id',
            'bookingId': 'booking-id',
            'status': 'awaiting_confirmation',
            'pendingConfirmationBy': 'client',
            'trip': {'id': 'trip-id'},
          },
        },
      };

      expect(
        responseMatchesAnyReference(payload, const ['driver-request-id']),
        isTrue,
      );
      expect(
        responseMatchesAnyReference(payload, const ['booking-id']),
        isTrue,
      );
      expect(extractTripId(payload), 'trip-id');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:gadidost_client/widgets/booking_order_card.dart';

void main() {
  final now = DateTime(2026, 12, 4, 18, 0);

  test('formatBookingTime says Today / Yesterday / date', () {
    expect(
      formatBookingTime(DateTime(2026, 12, 4, 14, 36), now: now),
      'Today, 02:36 PM',
    );
    expect(
      formatBookingTime(DateTime(2026, 12, 3, 0, 5), now: now),
      'Yesterday, 12:05 AM',
    );
    expect(
      formatBookingTime(DateTime(2026, 11, 28, 9, 0), now: now),
      '28 Nov, 09:00 AM',
    );
    expect(
      formatBookingTime(DateTime(2025, 1, 2, 12, 0), now: now),
      '2 Jan 2025, 12:00 PM',
    );
    expect(formatBookingTime(null), '');
  });

  test('only finished bookings count as past', () {
    for (final s in ['completed', 'delivered', 'cancelled', 'Cancelled']) {
      expect(isFinishedBooking(s), isTrue, reason: s);
    }
    for (final s in ['pending', 'confirmed', 'in_transit', 'picked_up']) {
      expect(isFinishedBooking(s), isFalse, reason: s);
    }
  });
}

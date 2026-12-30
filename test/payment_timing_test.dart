import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/models/order.dart';

void main() {
  Order order({
    required String status,
    required String paymentTiming,
    String paymentStatus = 'not_started',
    String? paymentProvider,
    String? paidAt,
  }) {
    return Order.fromJson({
      'id': 7,
      'user_id': 'patient-id',
      'status': status,
      'payment_timing': paymentTiming,
      'payment_status': paymentStatus,
      'payment_provider': paymentProvider,
      'paid_at': paidAt,
      'test_list': ['CBC'],
      'price': 499,
      'timeline': <Map<String, dynamic>>[],
      'created_at': '2026-12-30T10:00:00Z',
    });
  }

  group('report-delivery payment timing', () {
    test('deferred bookings do not request payment before delivery', () {
      final booking = order(
        status: 'confirmed',
        paymentTiming: 'at_report_delivery',
      );

      expect(booking.paymentTiming, 'at_report_delivery');
      expect(booking.canPayOnlineNow, isFalse);
      expect(booking.requiresOnlinePayment, isFalse);
    });

    test('online checkout becomes available when report is out for delivery', () {
      final inTransit = order(
        status: 'report_out_for_delivery',
        paymentTiming: 'at_report_delivery',
      );
      final delivered = order(
        status: 'report_delivered',
        paymentTiming: 'at_report_delivery',
      );

      expect(inTransit.canPayOnlineNow, isTrue);
      expect(delivered.canPayOnlineNow, isTrue);
    });

    test('prevents another online payment after cash settlement', () {
      final cashPaid = order(
        status: 'report_delivered',
        paymentTiming: 'at_report_delivery',
        paymentStatus: 'paid',
        paymentProvider: 'cash',
        paidAt: '2026-12-30T11:00:00Z',
      );

      expect(cashPaid.isPaid, isTrue);
      expect(cashPaid.canPayOnlineNow, isFalse);
      expect(cashPaid.paymentProvider, 'cash');
    });

    test('keeps at-booking retry behavior unchanged', () {
      final failedBookingPayment = order(
        status: 'payment_pending',
        paymentTiming: 'at_booking',
        paymentStatus: 'failed',
      );

      expect(failedBookingPayment.requiresOnlinePayment, isTrue);
      expect(failedBookingPayment.canPayOnlineNow, isTrue);
    });
  });
}

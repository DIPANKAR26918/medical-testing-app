import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/models/order.dart';
import 'package:medical_diagnostic_app/screens/order_details_screen.dart';
import 'package:medical_diagnostic_app/utils/app_theme.dart';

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

  group('OrderDetailsScreen payment hierarchy', () {
    testWidgets(
      'keeps tests, collection, payment, and booking details in distinct cards',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final booking = order(
          status: 'confirmed',
          paymentTiming: 'at_report_delivery',
        ).copyWith(
          bookingSource: 'direct_test',
          patientName: 'Dipankar Sarkar',
          patientPhoneNumber: '+919907329840',
          patientLocationAddress: 'Pundibari, West Bengal, 736165',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: OrderDetailsScreen(order: booking, liveUpdates: false),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        final testsCard = find.byKey(const ValueKey('booked-tests-card'));
        final collectionCard = find.byKey(
          const ValueKey('collection-details-card'),
        );
        final paymentCard = find.byKey(const ValueKey('payment-details-card'));
        final bookingCard = find.byKey(const ValueKey('booking-details-card'));

        expect(testsCard, findsOneWidget);
        expect(collectionCard, findsOneWidget);
        expect(paymentCard, findsOneWidget);
        expect(bookingCard, findsOneWidget);
        for (var index = 0; index < 6; index++) {
          expect(
            find.byKey(ValueKey('order-details-section-$index')),
            findsOneWidget,
          );
        }
        expect(
          find.byKey(const ValueKey('order-details-section-6')),
          findsNothing,
        );

        // Fulfillment mode lives under Collection details, not repeated on tests.
        expect(find.text('Home sample collection'), findsNothing);
        expect(find.text('Home collection'), findsOneWidget);

        // Payment info lives inside Payment details, not inside Booked tests.
        expect(
          find.descendant(
            of: testsCard,
            matching: find.byKey(const ValueKey('payment-summary-strip')),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: paymentCard,
            matching: find.byKey(const ValueKey('payment-summary-strip')),
          ),
          findsOneWidget,
        );
        expect(find.text('Payment details'), findsOneWidget);
        expect(find.text('Due on delivery'), findsOneWidget);
        expect(find.text('At report delivery'), findsOneWidget);
        expect(find.text('Cash or online'), findsOneWidget);
        expect(find.text('Pay when the report arrives'), findsOneWidget);
        expect(find.text('₹499'), findsOneWidget);

        final statusTop = tester.getTopLeft(find.text('Order status')).dy;
        final testsTop = tester.getTopLeft(testsCard).dy;
        final collectionTop = tester.getTopLeft(collectionCard).dy;
        final paymentTop = tester.getTopLeft(paymentCard).dy;
        final bookingTop = tester.getTopLeft(bookingCard).dy;
        expect(statusTop, lessThan(testsTop));
        expect(testsTop, lessThan(collectionTop));
        expect(collectionTop, lessThan(paymentTop));
        expect(paymentTop, lessThan(bookingTop));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('keeps available patient demographics when the name is absent', (
      tester,
    ) async {
      final booking = Order(
        orderId: '88',
        userId: 'patient-id',
        prescriptionImagePath: '',
        bookingSource: 'direct_test',
        status: 'confirmed',
        testList: const ['CBC'],
        price: 499,
        patientAge: 34,
        patientGender: 'Female',
        patientPhoneNumber: '+919876543210',
        timeline: const [],
        createdAt: DateTime.utc(2026, 12, 30, 10),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getLightTheme(),
          home: OrderDetailsScreen(order: booking, liveUpdates: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('Booking details'), findsOneWidget);
      expect(find.text('34 yrs, Female'), findsOneWidget);
      expect(find.text('+919876543210'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('shows cash receipt inside payment details when paid', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cashPaid = order(
        status: 'report_delivered',
        paymentTiming: 'at_report_delivery',
        paymentStatus: 'paid',
        paymentProvider: 'cash',
        paidAt: '2026-12-30T11:00:00Z',
      ).copyWith(bookingSource: 'direct_test');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getLightTheme(),
          home: OrderDetailsScreen(order: cashPaid, liveUpdates: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      final paymentCard = find.byKey(const ValueKey('payment-details-card'));
      expect(
        find.descendant(of: paymentCard, matching: find.text('Paid')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: paymentCard, matching: find.text('Cash')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: paymentCard,
          matching: find.text('Paid in cash at report delivery'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides unpaid due strip on cancelled bookings', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cancelled = order(
        status: 'cancelled',
        paymentTiming: 'at_report_delivery',
      ).copyWith(bookingSource: 'direct_test');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getLightTheme(),
          home: OrderDetailsScreen(order: cancelled, liveUpdates: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.byKey(const ValueKey('payment-summary-strip')), findsNothing);
      expect(find.text('Pay when the report arrives'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

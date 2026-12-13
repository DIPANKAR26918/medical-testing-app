import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/models/order.dart';
import 'package:medical_diagnostic_app/widgets/home/active_booking_strip.dart';

void main() {
  testWidgets('active order cards forward taps to the selected order', (
    tester,
  ) async {
    final order = Order(
      orderId: 'order-123',
      userId: 'user-123',
      prescriptionImagePath: '',
      status: 'payment_pending',
      testList: const ['Complete Blood Count'],
      price: 650,
      timeline: const [],
      createdAt: DateTime(2026, 12, 12),
    );

    Order? tappedOrder;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActiveBookingStrip(
            orders: [order],
            onOrderTap: (selectedOrder) => tappedOrder = selectedOrder,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Complete Blood Count'));
    await tester.pump();

    expect(tappedOrder, same(order));
    expect(find.text('Payment Pending'), findsOneWidget);
  });
}

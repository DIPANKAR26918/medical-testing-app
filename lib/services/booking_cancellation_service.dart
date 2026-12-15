import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/order.dart';

class BookingCancellationService {
  BookingCancellationService({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? Supabase.instance.client;

  Future<Order> cancelBooking(String orderId) async {
    final parsedOrderId = int.tryParse(orderId);
    if (parsedOrderId == null || parsedOrderId <= 0) {
      throw const BookingCancellationException(
        'This booking could not be identified. Reopen it and try again.',
        code: 'invalid_booking_order',
      );
    }

    final session = _client.auth.currentSession;
    if (session == null) {
      throw const BookingCancellationException(
        'Your session has expired. Sign in again before cancelling.',
        code: 'authentication_required',
      );
    }

    try {
      final response = await _client.functions.invoke(
        'cancel-booking',
        headers: <String, String>{
          'Authorization': 'Bearer ${session.accessToken}',
        },
        body: <String, dynamic>{'order_id': parsedOrderId},
      );
      final payload = _asMap(response.data);

      if (response.status < 200 || response.status >= 300) {
        throw _exceptionFor(payload['error']?.toString());
      }

      final orderPayload = payload['order'];
      if (orderPayload is! Map) {
        throw const BookingCancellationException(
          'The booking was cancelled, but its latest status could not be loaded. Reopen Bookings to refresh.',
          code: 'cancellation_saved_refresh_required',
        );
      }

      return Order.fromJson(Map<String, dynamic>.from(orderPayload));
    } on FunctionException catch (error) {
      final details = _asMap(error.details);
      throw _exceptionFor(details['error']?.toString());
    } on BookingCancellationException {
      rethrow;
    } catch (_) {
      throw const BookingCancellationException(
        'Could not reach the cancellation service. Check your connection and try again.',
        code: 'cancellation_service_unreachable',
      );
    }
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        return const <String, dynamic>{};
      }
    }
    return const <String, dynamic>{};
  }

  static BookingCancellationException _exceptionFor(String? code) {
    return switch (code) {
      'booking_already_assigned' =>
        const BookingCancellationException(
          'An agent has already been assigned, so this booking can no longer be cancelled.',
          code: 'booking_already_assigned',
        ),
      'booking_not_found' =>
        const BookingCancellationException(
          'This booking could not be found. Refresh Bookings and try again.',
          code: 'booking_not_found',
        ),
      'booking_not_cancellable' =>
        const BookingCancellationException(
          'This booking has moved beyond the cancellation stage.',
          code: 'booking_not_cancellable',
        ),
      'refund_review_required' =>
        const BookingCancellationException(
          'We could not verify the captured payment details. Please contact support before cancelling this booking.',
          code: 'refund_review_required',
        ),
      'authentication_required' =>
        const BookingCancellationException(
          'Your session has expired. Sign in again and retry.',
          code: 'authentication_required',
        ),
      'cancellation_saved_refresh_required' =>
        const BookingCancellationException(
          'The booking was cancelled. Reopen Bookings to refresh its latest status.',
          code: 'cancellation_saved_refresh_required',
        ),
      _ => const BookingCancellationException(
        'The booking could not be cancelled right now. Please try again.',
        code: 'cancellation_failed',
      ),
    };
  }
}

class BookingCancellationException implements Exception {
  const BookingCancellationException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

import 'medical_test.dart';
import 'collection_slot.dart';
import '../utils/app_time.dart';

// Order model for Supabase database
class Order {
  final String orderId;
  final String userId;
  final String prescriptionImagePath;
  final String bookingSource;
  final String fulfillmentMode;
  final String
  status; // uploaded, confirmed, assigned, collected, testing, completed
  final List<String> testList;
  final double price;
  final String? agentId;
  final String? patientName;
  final String? patientPhoneNumber;
  final int? patientAge;
  final String? patientGender;
  final String? collectionAddressId;
  final String? patientLocationAddress;
  final double? patientLocationLatitude;
  final double? patientLocationLongitude;
  final String? patientLocationType;
  final List<Map<String, dynamic>> timeline;
  final DateTime createdAt;
  final DateTime? reviewStartedAt;
  final DateTime? testsPreparedAt;
  final DateTime? userConfirmedAt;
  final CollectionSlot? collectionSlot;
  final DateTime? collectionSlotBookedAt;
  final String paymentTiming;
  final String paymentStatus;
  final String? paymentProvider;
  final DateTime? paidAt;
  final String cancellationRefundStatus;
  final int? cancellationRefundAmountPaise;
  final String? cancellationRefundError;

  Order({
    required this.orderId,
    required this.userId,
    required this.prescriptionImagePath,
    this.bookingSource = 'prescription',
    this.fulfillmentMode = 'home_collection',
    required this.status,
    required this.testList,
    required this.price,
    this.agentId,
    this.patientName,
    this.patientPhoneNumber,
    this.patientAge,
    this.patientGender,
    this.collectionAddressId,
    this.patientLocationAddress,
    this.patientLocationLatitude,
    this.patientLocationLongitude,
    this.patientLocationType,
    required this.timeline,
    required this.createdAt,
    this.reviewStartedAt,
    this.testsPreparedAt,
    this.userConfirmedAt,
    this.collectionSlot,
    this.collectionSlotBookedAt,
    this.paymentTiming = 'at_booking',
    this.paymentStatus = 'not_started',
    this.paymentProvider,
    this.paidAt,
    this.cancellationRefundStatus = 'not_requested',
    this.cancellationRefundAmountPaise,
    this.cancellationRefundError,
  });

  // Convert Supabase row to Order object
  factory Order.fromJson(Map<String, dynamic> json) {
    return Order(
      orderId: json['id'].toString(),
      userId: json['user_id'] ?? '',
      prescriptionImagePath: json['prescription_image_url'] ?? '',
      bookingSource: _parseBookingSource(json['booking_source']),
      fulfillmentMode: _parseFulfillmentMode(json['fulfillment_mode']),
      status: json['status'] ?? 'uploaded',
      testList: List<String>.from(json['test_list'] ?? []),
      price: (json['price'] ?? 0).toDouble(),
      agentId: json['agent_id'],
      patientName: json['patient_name'],
      patientPhoneNumber: json['patient_phone_number'],
      patientAge: _parseAge(json['patient_age']),
      patientGender: json['patient_gender'],
      collectionAddressId: json['collection_address_id']?.toString(),
      patientLocationAddress: json['patient_location_address'],
      patientLocationLatitude: _parseDouble(json['patient_latitude']),
      patientLocationLongitude: _parseDouble(json['patient_longitude']),
      patientLocationType: json['patient_location_type'],
      timeline: List<Map<String, dynamic>>.from(json['timeline'] ?? []),
      createdAt: AppTime.parseUtc(json['created_at']) ?? AppTime.nowUtc(),
      reviewStartedAt: _parseDate(json['review_started_at']),
      testsPreparedAt: _parseDate(json['tests_prepared_at']),
      userConfirmedAt: _parseDate(json['user_confirmed_at']),
      collectionSlot: CollectionSlot.fromOrderJson(json),
      collectionSlotBookedAt: _parseDate(json['collection_slot_booked_at']),
      paymentTiming: _parsePaymentTiming(json['payment_timing']),
      paymentStatus: _parsePaymentStatus(json['payment_status']),
      paymentProvider: json['payment_provider']?.toString(),
      paidAt: _parseDate(json['paid_at']),
      cancellationRefundStatus: _parseCancellationRefundStatus(
        json['cancellation_refund_status'],
      ),
      cancellationRefundAmountPaise: _parseAge(
        json['cancellation_refund_amount_paise'],
      ),
      cancellationRefundError: json['cancellation_refund_error']?.toString(),
    );
  }

  // Convert Order object to JSON for Supabase
  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'prescription_image_url': prescriptionImagePath,
      'booking_source': bookingSource,
      'fulfillment_mode': fulfillmentMode,
      'status': status,
      'test_list': testList,
      'price': price,
      'agent_id': agentId,
      'patient_name': patientName,
      'patient_phone_number': patientPhoneNumber,
      'patient_age': patientAge,
      'patient_gender': patientGender,
      'collection_address_id': collectionAddressId,
      'patient_location_address': patientLocationAddress,
      'patient_latitude': patientLocationLatitude,
      'patient_longitude': patientLocationLongitude,
      'patient_location_type': patientLocationType,
      'collection_slot_start_at': collectionSlot == null
          ? null
          : AppTime.utcIsoString(collectionSlot!.startUtc),
      'collection_slot_end_at': collectionSlot == null
          ? null
          : AppTime.utcIsoString(collectionSlot!.endUtc),
      'collection_slot_timezone': collectionSlot?.timeZone,
      'collection_slot_booked_at': collectionSlotBookedAt == null
          ? null
          : AppTime.utcIsoString(collectionSlotBookedAt!),
      'payment_timing': paymentTiming,
      'payment_status': paymentStatus,
      'payment_provider': paymentProvider,
      'paid_at': paidAt == null ? null : AppTime.utcIsoString(paidAt!),
      'timeline': timeline,
      'created_at': AppTime.utcIsoString(createdAt),
    };
  }

  // Create a copy with updated fields (for immutability)
  Order copyWith({
    String? orderId,
    String? userId,
    String? prescriptionImagePath,
    String? bookingSource,
    String? fulfillmentMode,
    String? status,
    List<String>? testList,
    double? price,
    String? agentId,
    String? patientName,
    String? patientPhoneNumber,
    int? patientAge,
    String? patientGender,
    String? collectionAddressId,
    String? patientLocationAddress,
    double? patientLocationLatitude,
    double? patientLocationLongitude,
    String? patientLocationType,
    List<Map<String, dynamic>>? timeline,
    DateTime? createdAt,
    DateTime? reviewStartedAt,
    DateTime? testsPreparedAt,
    DateTime? userConfirmedAt,
    CollectionSlot? collectionSlot,
    DateTime? collectionSlotBookedAt,
    String? paymentTiming,
    String? paymentStatus,
    String? paymentProvider,
    DateTime? paidAt,
    String? cancellationRefundStatus,
    int? cancellationRefundAmountPaise,
    String? cancellationRefundError,
  }) {
    return Order(
      orderId: orderId ?? this.orderId,
      userId: userId ?? this.userId,
      prescriptionImagePath:
          prescriptionImagePath ?? this.prescriptionImagePath,
      bookingSource: bookingSource ?? this.bookingSource,
      fulfillmentMode: fulfillmentMode ?? this.fulfillmentMode,
      status: status ?? this.status,
      testList: testList ?? this.testList,
      price: price ?? this.price,
      agentId: agentId ?? this.agentId,
      patientName: patientName ?? this.patientName,
      patientPhoneNumber: patientPhoneNumber ?? this.patientPhoneNumber,
      patientAge: patientAge ?? this.patientAge,
      patientGender: patientGender ?? this.patientGender,
      collectionAddressId: collectionAddressId ?? this.collectionAddressId,
      patientLocationAddress:
          patientLocationAddress ?? this.patientLocationAddress,
      patientLocationLatitude:
          patientLocationLatitude ?? this.patientLocationLatitude,
      patientLocationLongitude:
          patientLocationLongitude ?? this.patientLocationLongitude,
      patientLocationType: patientLocationType ?? this.patientLocationType,
      timeline: timeline ?? this.timeline,
      createdAt: createdAt ?? this.createdAt,
      reviewStartedAt: reviewStartedAt ?? this.reviewStartedAt,
      testsPreparedAt: testsPreparedAt ?? this.testsPreparedAt,
      userConfirmedAt: userConfirmedAt ?? this.userConfirmedAt,
      collectionSlot: collectionSlot ?? this.collectionSlot,
      collectionSlotBookedAt:
          collectionSlotBookedAt ?? this.collectionSlotBookedAt,
      paymentTiming: paymentTiming ?? this.paymentTiming,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentProvider: paymentProvider ?? this.paymentProvider,
      paidAt: paidAt ?? this.paidAt,
      cancellationRefundStatus:
          cancellationRefundStatus ?? this.cancellationRefundStatus,
      cancellationRefundAmountPaise:
          cancellationRefundAmountPaise ?? this.cancellationRefundAmountPaise,
      cancellationRefundError:
          cancellationRefundError ?? this.cancellationRefundError,
    );
  }

  static int? _parseAge(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  static double? _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static DateTime? _parseDate(dynamic value) {
    return AppTime.parseUtc(value);
  }

  static String _parseBookingSource(dynamic value) {
    final source = value?.toString().trim().toLowerCase();
    return source == 'direct_test' ? 'direct_test' : 'prescription';
  }

  static String _parseFulfillmentMode(dynamic value) {
    final mode = value?.toString().trim().toLowerCase();
    return mode == 'lab_visit' ? 'lab_visit' : 'home_collection';
  }

  static String _parseCancellationRefundStatus(dynamic value) {
    final status = value?.toString().trim().toLowerCase() ?? '';
    const supported = <String>{
      'not_requested',
      'awaiting_payment_capture',
      'pending',
      'processed',
      'failed',
    };
    return supported.contains(status) ? status : 'not_requested';
  }

  static String _normalizedStatus(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
  }

  static String _parsePaymentTiming(dynamic value) {
    final timing = value?.toString().trim().toLowerCase() ?? '';
    return timing == 'at_report_delivery' ? 'at_report_delivery' : 'at_booking';
  }

  static String _parsePaymentStatus(dynamic value) {
    final status = value
            ?.toString()
            .trim()
            .toLowerCase()
            .replaceAll('-', '_')
            .replaceAll(' ', '_') ??
        '';
    const supported = <String>{
      'not_required',
      'not_started',
      'pending',
      'authorized',
      'paid',
      'failed',
      'partially_refunded',
      'refunded',
    };
    return supported.contains(status) ? status : 'not_started';
  }

  bool get isDirectTestBooking => bookingSource == 'direct_test';

  bool get isPrescriptionBooking => !isDirectTestBooking;

  bool get isLabVisit => fulfillmentMode == 'lab_visit';

  bool get hasBookedSlot => collectionSlot != null;

  bool get requiresOnlinePayment =>
      status
              .trim()
              .toLowerCase()
              .replaceAll('-', '_')
              .replaceAll(' ', '_') ==
          'payment_pending' &&
      (paymentStatus == 'pending' || paymentStatus == 'failed');

  bool get canPayOnlineNow {
    if (requiresOnlinePayment) return true;
    final normalizedStatus = _normalizedStatus(status);
    return paymentTiming == 'at_report_delivery' &&
        const <String>{'report_out_for_delivery', 'report_delivered'}
            .contains(normalizedStatus) &&
        const <String>{'not_started', 'failed'}.contains(paymentStatus);
  }

  bool get isPaid =>
      (paymentStatus == 'paid' ||
          paymentStatus == 'partially_refunded' ||
          paymentStatus == 'refunded') &&
      paidAt != null;

  bool get hasRefund =>
      paymentStatus == 'partially_refunded' || paymentStatus == 'refunded';

  bool get isCancelled => _normalizedStatus(status) == 'cancelled';

  /// UI eligibility only. The cancellation RPC re-checks this atomically.
  bool get canCancelBeforeAgentAssignment =>
      agentId == null &&
      const <String>{
        'uploaded',
        'processing',
        'under_review',
        'awaiting_user_approval',
        'booking_requested',
        'booking_confirmed',
        'confirmed',
        'payment_pending',
      }.contains(_normalizedStatus(status));
}

class PrescriptionOrderTest {
  const PrescriptionOrderTest({
    required this.test,
    required this.selectedByUser,
  });

  final MedicalTest test;
  final bool selectedByUser;

  factory PrescriptionOrderTest.fromJson(Map<String, dynamic> json) {
    final nested = json['medical_tests'];
    final testJson = nested is Map
        ? Map<String, dynamic>.from(nested)
        : <String, dynamic>{'id': json['medical_test_id']};
    return PrescriptionOrderTest(
      test: MedicalTest.fromJson(testJson),
      selectedByUser: json['selected_by_user'] == true,
    );
  }
}

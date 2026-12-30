import 'dart:async';

import 'package:flutter/material.dart';

import '../models/index.dart';
import '../services/index.dart';
import '../services/direct_booking_service.dart';
import '../utils/index.dart';
import '../utils/location_display_formatter.dart';
import '../widgets/collection_slot_picker.dart';
import '../widgets/testified_glyph.dart';
import '../widgets/medical_test_catalog/medical_test_catalog_widgets.dart';
import 'prescription_review_screen.dart';

const Color _pageBackground = PrescriptionFlowTheme.background;
const Color _surface = PrescriptionFlowTheme.surface;

const Color _ink = PrescriptionFlowTheme.ink;
const Color _text = PrescriptionFlowTheme.text;
const Color _muted = PrescriptionFlowTheme.muted;

const Color _primary = PrescriptionFlowTheme.primary;
const Color _primarySoft = PrescriptionFlowTheme.primaryContainer;
const Color _primaryOutline = PrescriptionFlowTheme.primaryOutline;

const Color _success = PrescriptionFlowTheme.success;
const Color _successSoft = PrescriptionFlowTheme.successContainer;
const Color _successLine = Color(0xFF9BD3AE);

const Color _danger = PrescriptionFlowTheme.danger;
const Color _border = PrescriptionFlowTheme.outline;
const Color _futureLine = Color(0xFFDCE4EE);

class OrderDetailsScreen extends StatefulWidget {
  const OrderDetailsScreen({
    required this.order,
    this.liveUpdates = true,
    super.key,
  });

  final Order order;
  final bool liveUpdates;

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  StorageService? _storageService;
  FirestoreService? _firestoreService;
  PaymentService? _paymentService;

  Future<String>? _signedUrlFuture;
  Future<List<PrescriptionOrderTest>>? _prescriptionTestsFuture;
  late Order _currentOrder;
  StreamSubscription<Order?>? _orderSubscription;
  Set<String> _selectedTestIds = <String>{};
  int _recommendationCount = 0;
  bool _confirming = false;
  bool _schedulingSlot = false;
  bool _paying = false;
  bool _cancelling = false;

  Order get order => _currentOrder;
  bool get _canCancelBooking => order.canCancelBeforeAgentAssignment;
  bool get _isAwaitingApproval =>
      order.isPrescriptionBooking &&
      _normalizeStatus(order.status) == 'awaiting_user_approval';
  bool get _isAwaitingPayment =>
      _normalizeStatus(order.status) == 'payment_pending';
  bool get _canPayNow => order.canPayOnlineNow;

  @override
  void initState() {
    super.initState();
    _currentOrder = widget.order;
    _preparePrescriptionUrl();
    _preparePrescriptionTests();
    if (widget.liveUpdates) _subscribeToOrder();
  }

  @override
  void didUpdateWidget(covariant OrderDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final orderChanged = oldWidget.order.orderId != widget.order.orderId;
    _currentOrder = widget.order;

    if (oldWidget.order.prescriptionImagePath !=
        widget.order.prescriptionImagePath) {
      _preparePrescriptionUrl();
    }

    if (oldWidget.order.status != widget.order.status || orderChanged) {
      _preparePrescriptionTests();
    }

    if (orderChanged && widget.liveUpdates) _subscribeToOrder();
  }

  @override
  void dispose() {
    _orderSubscription?.cancel();
    _paymentService?.dispose();
    super.dispose();
  }

  void _subscribeToOrder() {
    _orderSubscription?.cancel();
    _orderSubscription = (_firestoreService ??= FirestoreService())
        .streamOrder(order.orderId)
        .listen((updatedOrder) {
          if (!mounted || updatedOrder == null) return;

          final prescriptionChanged =
              updatedOrder.prescriptionImagePath !=
              _currentOrder.prescriptionImagePath;
          final statusChanged = updatedOrder.status != _currentOrder.status;

          setState(() => _currentOrder = updatedOrder);
          if (prescriptionChanged) {
            _preparePrescriptionUrl();
          }
          if (statusChanged) {
            _preparePrescriptionTests();
          }
        });
  }

  void _preparePrescriptionUrl() {
    final path = order.prescriptionImagePath.trim();

    if (path.isEmpty) {
      _signedUrlFuture = null;
      return;
    }

    _signedUrlFuture = (_storageService ??= StorageService()).createSignedUrl(
      path,
      expiresInSeconds: 3600,
    );
  }

  void _preparePrescriptionTests() {
    if (!_isAwaitingApproval) {
      _prescriptionTestsFuture = null;
      _selectedTestIds = <String>{};
      _recommendationCount = 0;
      return;
    }

    final future = (_firestoreService ??= FirestoreService())
        .fetchPrescriptionTests(order.orderId);
    _prescriptionTestsFuture = future;
    future.then((tests) {
      if (!mounted || _prescriptionTestsFuture != future) return;
      setState(() {
        _recommendationCount = tests.length;
        _selectedTestIds = tests
            .where((item) => item.selectedByUser)
            .map((item) => item.test.id)
            .toSet();
        if (_selectedTestIds.isEmpty) {
          _selectedTestIds = tests.map((item) => item.test.id).toSet();
        }
      });
    });
  }

  void _toggleTest(String testId, bool selected) {
    if (_confirming) return;
    setState(() {
      if (selected) {
        _selectedTestIds.add(testId);
      } else {
        _selectedTestIds.remove(testId);
      }
    });
  }

  Future<void> _confirmBooking() async {
    if (_confirming) return;
    setState(() => _confirming = true);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => PrescriptionReviewScreen(order: order)),
    );
    if (mounted) setState(() => _confirming = false);
  }

  Future<void> _scheduleDirectSlot() async {
    if (_schedulingSlot) return;
    final selected = await showCollectionSlotPicker(
      context,
      current: order.collectionSlot,
      labVisit: order.isLabVisit,
    );
    if (!mounted || selected == null) return;

    setState(() => _schedulingSlot = true);
    try {
      final updated = await DirectBookingService().scheduleExistingBooking(
        orderId: order.orderId,
        collectionSlot: selected,
      );
      if (!mounted) return;
      setState(() => _currentOrder = updated);
    } on DirectBookingException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _schedulingSlot = false);
    }
  }

  Future<void> _payNow() async {
    if (_paying || !_canPayNow) return;
    setState(() => _paying = true);

    try {
      final paidOrder = await (_paymentService ??= PaymentService())
          .payForOrder(order);
      if (!mounted) return;
      setState(() => _currentOrder = paidOrder);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              paidOrder.isCancelled
                  ? 'This booking was cancelled. Any captured payment is being refunded.'
                  : 'Payment verified successfully.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on PaymentException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  Future<void> _cancelBooking() async {
    if (_cancelling || !_canCancelBooking) return;

    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel this booking?'),
        content: const Text(
          'This booking can be cancelled only before an agent is assigned. '
          'If your payment has already been captured, a refund will be '
          'requested to the same payment method. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep booking'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: _danger),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );

    if (!mounted || shouldCancel != true) return;

    setState(() => _cancelling = true);
    try {
      final cancelledOrder = await BookingCancellationService().cancelBooking(
        order.orderId,
      );
      if (!mounted) return;

      setState(() => _currentOrder = cancelledOrder);
      final message = switch (cancelledOrder.cancellationRefundStatus) {
        'pending' =>
          'Booking cancelled. Your refund is being arranged to the original payment method.',
        'awaiting_payment_capture' =>
          'Booking cancelled. Any payment captured afterwards will be refunded automatically.',
        'processed' =>
          'Booking cancelled. Your refund has been processed to the original payment method.',
        'failed' =>
          'Booking cancelled, but the refund needs attention. Please contact Testified support.',
        _ => 'Your booking has been cancelled.',
      };

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
        );
    } on BookingCancellationException catch (error) {
      if (!mounted) return;

      if (error.code == 'booking_already_assigned' ||
          error.code == 'booking_not_cancellable') {
        try {
          final latest = await (_firestoreService ??= FirestoreService())
              .getOrder(order.orderId);
          if (mounted && latest != null) {
            setState(() => _currentOrder = latest);
          }
        } catch (_) {
          // Keep the server's cancellation decision as the source of truth.
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _checkCancellationRefundStatus() async {
    if (_cancelling || !order.isCancelled) return;

    setState(() => _cancelling = true);
    try {
      final refreshedOrder = await BookingCancellationService().cancelBooking(
        order.orderId,
      );
      if (!mounted) return;
      setState(() => _currentOrder = refreshedOrder);

      final message = switch (refreshedOrder.cancellationRefundStatus) {
        'processed' => 'Your refund has been processed.',
        'failed' =>
          'The refund needs attention. Please contact Testified support.',
        'awaiting_payment_capture' =>
          'Payment is still being confirmed. Any captured amount will be refunded automatically.',
        _ => 'Your refund status is still being updated.',
      };
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
        );
    } on BookingCancellationException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  void _openAllUpdates() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrackingUpdatesScreen(order: order),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trackingStages = _trackingStagesFor(order);
    final presentation = _presentationForOrder(order);
    final stageTimes = _buildStageTimes(order);
    final hasCollectionAddress =
        !order.isLabVisit &&
        order.patientLocationAddress?.trim().isNotEmpty == true;
    final showCollectionDetails =
        order.collectionSlot != null ||
        order.isDirectTestBooking ||
        hasCollectionAddress;
    final waitingForDirectSlot =
        order.isDirectTestBooking &&
        order.collectionSlot == null &&
        presentation.title == 'Choose your appointment slot';

    final sections = <Widget>[
      if (!waitingForDirectSlot)
        _CompactTrackingCard(
          presentation: presentation,
          trackingStages: trackingStages,
          stageTimes: stageTimes,
          actionRequired: _isAwaitingPayment,
          actionFailed: order.paymentStatus == 'failed',
          onSeeAllUpdates: _openAllUpdates,
        ),
      if (order.isCancelled &&
          order.cancellationRefundStatus != 'not_requested')
        _CancellationRefundStatus(
          order: order,
          checking: _cancelling,
          onCheckStatus: _checkCancellationRefundStatus,
        ),
      if (_isAwaitingApproval && _prescriptionTestsFuture != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: FutureBuilder<List<PrescriptionOrderTest>>(
            future: _prescriptionTestsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const _ApprovalLoadingCard();
              }
              if (snapshot.hasError || snapshot.data == null) {
                return _ApprovalErrorCard(
                  onRetry: () => setState(_preparePrescriptionTests),
                );
              }
              return _PrescriptionApprovalSection(
                recommendations: snapshot.data!,
                selectedIds: _selectedTestIds,
                onChanged: _toggleTest,
              );
            },
          ),
        ),
      if (waitingForDirectSlot && showCollectionDetails)
        _CollectionDetailsSection(
          order: order,
          schedulingSlot: _schedulingSlot,
          onChooseSlot: _scheduleDirectSlot,
        ),
      if (order.isDirectTestBooking && order.testList.isNotEmpty)
        _TestListSection(tests: order.testList, isDirectBooking: true)
      else if (order.isPrescriptionBooking &&
          !_isAwaitingApproval &&
          order.testList.isNotEmpty)
        _TestListSection(tests: order.testList, isDirectBooking: false)
      else if (order.isPrescriptionBooking &&
          !_isAwaitingApproval &&
          _signedUrlFuture != null)
        _PrescriptionPreview(
          signedUrlFuture: _signedUrlFuture!,
          heroTag:
              'prescription-${order.orderId}-${order.createdAt.microsecondsSinceEpoch}',
        ),
      if (!waitingForDirectSlot && showCollectionDetails)
        _CollectionDetailsSection(
          order: order,
          schedulingSlot: _schedulingSlot,
          onChooseSlot: _scheduleDirectSlot,
        ),
      if (order.price > 0 && !_isAwaitingApproval)
        _PaymentSummaryCard(order: order),
      if (order.isPrescriptionBooking &&
          (_isAwaitingApproval || order.testList.isNotEmpty) &&
          _signedUrlFuture != null)
        _PrescriptionPreview(
          signedUrlFuture: _signedUrlFuture!,
          heroTag:
              'prescription-${order.orderId}-${order.createdAt.microsecondsSinceEpoch}',
        ),
      if (_hasBookingMetadata(order)) _BookingMetaSection(order: order),
      if (_canCancelBooking)
        _CancelBookingCard(
          cancelling: _cancelling,
          onCancel: _cancelBooking,
        ),
    ];

    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: _border),
        ),
        leadingWidth: 52,
        leading: IconButton(
          onPressed: () => Navigator.maybePop(context),
          tooltip: 'Back',
          color: _ink,
          icon: const Icon(Icons.arrow_back_rounded, size: 22),
        ),
        titleSpacing: 0,
        title: const Text(
          'Order details',
          style: TextStyle(
            color: _ink,
            fontSize: 18.5,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.only(
            bottom: _isAwaitingApproval || _canPayNow ? 124 : 28,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < sections.length; index++) ...[
                if (index > 0) const _SectionBand(),
                sections[index],
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: _isAwaitingApproval
          ? _ApprovalBottomBar(
              selectedCount: _selectedTestIds.length,
              totalCount: _recommendationCount,
              confirming: _confirming,
              onConfirm: _confirmBooking,
            )
          : _canPayNow
          ? _PaymentBottomBar(
              amount: order.price,
              paying: _paying,
              onPay: _payNow,
            )
          : null,
    );
  }
}

class _CancellationRefundStatus extends StatelessWidget {
  const _CancellationRefundStatus({
    required this.order,
    required this.checking,
    required this.onCheckStatus,
  });

  final Order order;
  final bool checking;
  final VoidCallback onCheckStatus;

  @override
  Widget build(BuildContext context) {
    final state = order.cancellationRefundStatus;
    final (title, description, icon, color, background) = switch (state) {
      'awaiting_payment_capture' => (
        'Payment confirmation pending',
        'We are checking the payment status. Any amount captured after cancellation will be refunded automatically.',
        Icons.hourglass_top_rounded,
        _primary,
        _primarySoft,
      ),
      'pending' => (
        'Refund in progress',
        'Your refund is being arranged to the original payment method. Bank processing times may vary.',
        Icons.autorenew_rounded,
        _primary,
        _primarySoft,
      ),
      'processed' => (
        'Refund processed',
        'Razorpay has processed the refund to your original payment method. Your bank may take additional time to display it.',
        Icons.check_circle_outline_rounded,
        _success,
        _successSoft,
      ),
      _ => (
        'Refund needs attention',
        'The booking is cancelled, but the refund could not be initiated automatically. Please contact Testified support.',
        Icons.info_outline_rounded,
        _danger,
        Color(0xFFFFECEB),
      ),
    };

    return Container(
      width: double.infinity,
      color: background.withValues(alpha: .55),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  description,
                  style: const TextStyle(
                    color: _text,
                    fontSize: 12,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                if (order.cancellationRefundAmountPaise != null &&
                    order.cancellationRefundAmountPaise! > 0) ...[
                  const SizedBox(height: 7),
                  Text(
                    'Refund amount  ₹${(order.cancellationRefundAmountPaise! / 100).toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (state == 'pending') ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: checking ? null : onCheckStatus,
                      style: TextButton.styleFrom(
                        foregroundColor: _primary,
                        padding: const EdgeInsets.symmetric(horizontal: 0),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: checking
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _primary,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(
                        checking ? 'Checking…' : 'Check refund status',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

bool _hasPaymentInfo(Order order) {
  if (order.price <= 0 || order.paymentStatus == 'not_required') return false;
  if (order.isCancelled && !order.isPaid) return false;
  return true;
}

bool _hasBookingMetadata(Order order) {
  final name = order.patientName?.trim() ?? '';
  return name.isNotEmpty || order.patientPhoneNumber?.trim().isNotEmpty == true;
}

class _PaymentBadgeData {
  const _PaymentBadgeData({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;
}

_PaymentBadgeData _paymentBadgeFor(Order order) {
  if (order.paymentStatus == 'refunded') {
    return const _PaymentBadgeData(
      label: 'Refunded',
      foreground: _success,
      background: _successSoft,
    );
  }
  if (order.paymentStatus == 'partially_refunded') {
    return const _PaymentBadgeData(
      label: 'Partially refunded',
      foreground: _success,
      background: _successSoft,
    );
  }
  if (order.isPaid) {
    return const _PaymentBadgeData(
      label: 'Paid',
      foreground: _success,
      background: _successSoft,
    );
  }
  if (order.paymentStatus == 'authorized') {
    return const _PaymentBadgeData(
      label: 'Verifying',
      foreground: _primary,
      background: _primarySoft,
    );
  }
  if (order.paymentStatus == 'failed') {
    return const _PaymentBadgeData(
      label: 'Failed',
      foreground: _danger,
      background: Color(0xFFFFECEB),
    );
  }
  if (order.paymentTiming == 'at_report_delivery') {
    return const _PaymentBadgeData(
      label: 'Due on delivery',
      foreground: _primary,
      background: _primarySoft,
    );
  }
  return const _PaymentBadgeData(
    label: 'Due now',
    foreground: PrescriptionFlowTheme.warning,
    background: PrescriptionFlowTheme.warningContainer,
  );
}

class _PaymentSummaryStrip extends StatelessWidget {
  const _PaymentSummaryStrip({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final isRefunded = order.paymentStatus == 'refunded';
    final isPartiallyRefunded = order.paymentStatus == 'partially_refunded';
    final isPaid = order.isPaid;
    final isDeferred = order.paymentTiming == 'at_report_delivery';
    final isFailed = order.paymentStatus == 'failed';
    final isAuthorized = order.paymentStatus == 'authorized';

    final title = isRefunded
        ? 'Payment refunded'
        : isPartiallyRefunded
        ? 'Partially refunded'
        : isAuthorized
        ? 'Verifying online payment'
        : switch ((isPaid, isDeferred, order.paymentProvider)) {
            (true, true, 'cash') => 'Paid in cash at report delivery',
            (true, true, _) => 'Paid online at report delivery',
            (true, false, _) => 'Paid online at booking',
            (false, true, _) => 'Pay when the report arrives',
            (false, false, _) =>
              isFailed
                  ? 'Online payment unsuccessful'
                  : 'Pay online via Razorpay',
          };
    final subtitle = isRefunded
        ? 'Processed to your original payment method.'
        : isPartiallyRefunded
        ? 'A partial refund was processed to your payment method.'
        : isAuthorized
        ? 'Your payment status will update automatically.'
        : isPaid
        ? null
        : isDeferred
        ? (order.canPayOnlineNow
              ? 'Pay cash to your agent or tap Pay securely below.'
              : 'Pay in cash to the agent or online here when the report is out for delivery.')
        : (isFailed
              ? 'Use Pay securely below to retry.'
              : 'UPI, cards, net banking or wallets.');
    final icon = isPaid
        ? Icons.check_circle_rounded
        : isAuthorized
        ? Icons.hourglass_top_rounded
        : isFailed
        ? Icons.error_outline_rounded
        : isDeferred
        ? Icons.delivery_dining_outlined
        : Icons.lock_outline_rounded;
    final iconColor = isPaid
        ? _success
        : isFailed
        ? _danger
        : _primary;

    return Padding(
      key: const ValueKey('payment-summary-strip'),
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: subtitle == null
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: subtitle == null ? 0 : 1),
            child: Icon(icon, color: iconColor, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12.2,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: _text,
                      fontSize: 11.4,
                      height: 1.38,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentSummaryCard extends StatelessWidget {
  const _PaymentSummaryCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final showPaymentDetails = _hasPaymentInfo(order);
    final isNotRequired = order.paymentStatus == 'not_required';
    final badge = showPaymentDetails
        ? _paymentBadgeFor(order)
        : isNotRequired
        ? const _PaymentBadgeData(
            label: 'Not required',
            foreground: _muted,
            background: PrescriptionFlowTheme.surfaceMuted,
          )
        : null;
    final isDeferred = order.paymentTiming == 'at_report_delivery';
    final methodValue = order.isPaid
        ? (order.paymentProvider == 'cash'
              ? 'Cash'
              : 'Online (Razorpay)')
        : isDeferred
        ? 'Cash or online'
        : 'Online (Razorpay)';
    final timingValue = isDeferred ? 'At report delivery' : 'At booking';

    return Container(
      key: const ValueKey('payment-details-card'),
      width: double.infinity,
      color: _surface,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Payment details'),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Total amount',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (badge != null)
                      _StatusPill(
                        label: badge.label,
                        foreground: badge.foreground,
                        background: badge.background,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                AppHelpers.formatCurrency(order.price),
                style: const TextStyle(
                  color: _ink,
                  fontSize: 19,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (showPaymentDetails) ...[
            const SizedBox(height: 13),
            const Divider(height: 1, color: _border),
            const SizedBox(height: 13),
            _DetailKeyValueRow(
              label: order.isPaid ? 'When paid' : 'When to pay',
              value: timingValue,
            ),
            const SizedBox(height: 9),
            _DetailKeyValueRow(
              label: order.isPaid ? 'Paid via' : 'Payment mode',
              value: methodValue,
            ),
            if (order.isPaid && order.paidAt != null) ...[
              const SizedBox(height: 9),
              _DetailKeyValueRow(
                label: 'Paid on',
                value: _formatCompactDateTime(order.paidAt!),
              ),
            ],
            _PaymentSummaryStrip(order: order),
          ],
          if (order.hasRefund && !order.isCancelled) ...[
            const SizedBox(height: 14),
            _PaymentRefundCard(order: order),
          ],
        ],
      ),
    );
  }
}

class _DetailKeyValueRow extends StatelessWidget {
  const _DetailKeyValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: _ink,
              fontSize: 12.2,
              height: 1.3,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 10.5,
          height: 1.15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BookingMetaSection extends StatelessWidget {
  const _BookingMetaSection({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final name = order.patientName?.trim() ?? '';
    final phone = order.patientPhoneNumber?.trim() ?? '';
    final ageGender = <String>[
      if (order.patientAge != null && order.patientAge! > 0)
        '${order.patientAge} yrs',
      if (order.patientGender?.trim().isNotEmpty == true)
        order.patientGender!.trim(),
    ].join(', ');
    final patientValue = name.isEmpty
        ? ''
        : ageGender.isEmpty
        ? name
        : '$name ($ageGender)';

    return Container(
      key: const ValueKey('booking-details-card'),
      width: double.infinity,
      color: _surface,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Booking details'),
          const SizedBox(height: 13),
          if (patientValue.isNotEmpty) ...[
            _DetailKeyValueRow(label: 'Patient', value: patientValue),
            const SizedBox(height: 10),
          ],
          if (phone.isNotEmpty) ...[
            _DetailKeyValueRow(label: 'Phone', value: phone),
            const SizedBox(height: 10),
          ],
          _DetailKeyValueRow(
            label: 'Booked on',
            value: _formatCompactDateTime(order.createdAt),
          ),
        ],
      ),
    );
  }
}

class _CancelBookingCard extends StatelessWidget {
  const _CancelBookingCard({
    required this.cancelling,
    required this.onCancel,
  });

  final bool cancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: _surface,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: Column(
        children: [
          TextButton.icon(
            key: const ValueKey('cancel-booking-action'),
            onPressed: cancelling ? null : onCancel,
            style: TextButton.styleFrom(
              foregroundColor: _danger,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: cancelling
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _danger,
                    ),
                  )
                : const Icon(Icons.close_rounded, size: 18),
            label: Text(
              cancelling ? 'Cancelling…' : 'Cancel booking',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Available before a collection agent is assigned.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _muted,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionBand extends StatelessWidget {
  const _SectionBand();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 8,
      width: double.infinity,
      child: ColoredBox(color: Color(0xFFF3F5F9)),
    );
  }
}

class _PaymentRefundCard extends StatelessWidget {
  const _PaymentRefundCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final fullyRefunded = order.paymentStatus == 'refunded';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: _successSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.currency_rupee_rounded, color: _success, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullyRefunded ? 'Payment refunded' : 'Partial refund',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  fullyRefunded
                      ? 'The refund has been processed to your original payment method.'
                      : 'A partial refund has been processed to your original payment method.',
                  style: const TextStyle(
                    color: _text,
                    fontSize: 11.6,
                    height: 1.4,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Primary order-status summary.
///
/// The current state is intentionally first on the page. The complete event
/// history remains one tap away so the main page stays easy to scan.
class _CompactTrackingCard extends StatelessWidget {
  const _CompactTrackingCard({
    required this.presentation,
    required this.trackingStages,
    required this.stageTimes,
    required this.actionRequired,
    required this.actionFailed,
    required this.onSeeAllUpdates,
  });

  final _OrderStatusPresentation presentation;
  final List<_TrackingStage> trackingStages;
  final Map<int, DateTime> stageTimes;
  final bool actionRequired;
  final bool actionFailed;
  final VoidCallback onSeeAllUpdates;

  @override
  Widget build(BuildContext context) {
    final currentIndex = presentation.stageIndex.clamp(
      0,
      trackingStages.length - 1,
    );
    final currentStage = trackingStages[currentIndex];
    final currentTime = stageTimes[currentIndex];
    final nextStage = currentIndex < trackingStages.length - 1
        ? trackingStages[currentIndex + 1]
        : null;
    final isComplete =
        !presentation.isCancelled &&
        !actionRequired &&
        !actionFailed &&
        currentIndex == trackingStages.length - 1;
    final statusColor = presentation.isCancelled || actionFailed
        ? _danger
        : actionRequired
        ? _primary
        : _success;
    final statusContainer = presentation.isCancelled || actionFailed
        ? const Color(0xFFFFECEB)
        : actionRequired
        ? _primarySoft
        : _successSoft;
    final badgeLabel = presentation.isCancelled
        ? 'CANCELLED'
        : actionFailed
        ? 'PAYMENT FAILED'
        : actionRequired
        ? 'ACTION NEEDED'
        : isComplete
        ? 'COMPLETED'
        : 'IN PROGRESS';
    final nextLabel = presentation.isCancelled
        ? 'This booking is closed'
        : actionFailed
        ? 'Try payment again to confirm your booking'
        : actionRequired
        ? 'After payment: booking confirmed'
        : nextStage == null
        ? 'All booking steps are complete'
        : 'Next: ${nextStage.title}';
    final updatedLabel = currentTime == null
        ? 'Updates appear here automatically'
        : 'Updated ${_formatCompactDateTime(currentTime)}';
    final stepLabel = presentation.isCancelled
        ? 'Closed'
        : 'Step ${currentIndex + 1} of ${trackingStages.length}';
    final progress = presentation.isCancelled
        ? 0.0
        : (currentIndex + 1) / trackingStages.length;

    final heroBackground = presentation.isCancelled || actionFailed
        ? const Color(0xFFFFF8F7)
        : actionRequired
        ? const Color(0xFFF5F8FF)
        : _surface;

    return Semantics(
      container: true,
      label: presentation.isCancelled
          ? '${presentation.title}. Booking closed.'
          : '${presentation.title}. Step ${currentIndex + 1} of '
                '${trackingStages.length}.',
      child: Container(
        key: const ValueKey('booking-progress-card'),
        width: double.infinity,
        color: heroBackground,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionTitle(title: 'Order status'),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: statusContainer,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        alignment: Alignment.center,
                        child: presentation.isCancelled
                            ? Icon(
                                Icons.cancel_outlined,
                                color: statusColor,
                                size: 22,
                              )
                            : actionFailed
                            ? Icon(
                                Icons.error_outline_rounded,
                                color: statusColor,
                                size: 22,
                              )
                            : actionRequired
                            ? const TestifiedGlyph(
                                type: TestifiedGlyphType.lock,
                                size: 22,
                              )
                            : TestifiedGlyph(
                                type: currentStage.glyph,
                                size: 23,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              badgeLabel,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 10.5,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              presentation.title,
                              style: TextStyle(
                                color: presentation.isCancelled || actionFailed
                                    ? _danger
                                    : _ink,
                                fontSize: 19,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              updatedLabel,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 11.5,
                                height: 1.25,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    presentation.description,
                    style: const TextStyle(
                      color: _text,
                      fontSize: 13,
                      height: 1.44,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    stepLabel,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: _futureLine,
                      valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        presentation.isCancelled
                            ? Icons.info_outline_rounded
                            : Icons.arrow_forward_rounded,
                        color: statusColor,
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          nextLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _text,
                            fontSize: 12.2,
                            height: 1.28,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16, color: _border),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('booking-progress-timeline-action'),
                onTap: onSeeAllUpdates,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(16, 13, 14, 13),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'View all updates',
                          style: TextStyle(
                            color: _primary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: _primary,
                        size: 19,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full booking timeline with a clear current-state summary.
class TrackingUpdatesScreen extends StatefulWidget {
  const TrackingUpdatesScreen({
    required this.order,
    this.liveUpdates = true,
    super.key,
  });

  final Order order;
  final bool liveUpdates;

  @override
  State<TrackingUpdatesScreen> createState() => _TrackingUpdatesScreenState();
}

class _TrackingUpdatesScreenState extends State<TrackingUpdatesScreen> {
  late Order _order;
  StreamSubscription<Order?>? _subscription;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    if (widget.liveUpdates) _subscribe();
  }

  @override
  void didUpdateWidget(covariant TrackingUpdatesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order.orderId == widget.order.orderId) return;
    _order = widget.order;
    if (widget.liveUpdates) _subscribe();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _subscribe() {
    _subscription?.cancel();
    _subscription = FirestoreService().streamOrder(_order.orderId).listen((
      updated,
    ) {
      if (!mounted || updated == null) return;
      setState(() => _order = updated);
    });
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final journey = _buildTrackingJourney(order);
    final rawPresentation = _presentationForOrder(order);
    final presentation = _OrderStatusPresentation(
      title: rawPresentation.title,
      description: rawPresentation.description,
      stageIndex: journey.currentIndex,
      isCancelled: rawPresentation.isCancelled,
    );

    final timelineChildren = <Widget>[];
    for (var index = 0; index < journey.stages.length; index++) {
      final isCurrentMilestone =
          journey.currentGap == null && index == journey.currentIndex;
      timelineChildren.add(
        _FullTimelineRow(
          stage: journey.stages[index],
          stepNumber: index + 1,
          isCompleted: journey.isMilestoneCompleted(index),
          isCurrent: isCurrentMilestone,
          isLast: index == journey.stages.length - 1,
          time: journey.stageTimes[index],
          events: const [],
          isCancelled: presentation.isCancelled && index == 0,
        ),
      );

      if (index < journey.stages.length - 1) {
        final events = journey.eventsByGap[index] ?? const <_TrackingEvent>[];
        final currentEventIndex = journey.currentGap == index
            ? events.lastIndexWhere(
                (event) => event.status == journey.currentStatus,
              )
            : -1;

        for (var eventIndex = 0; eventIndex < events.length; eventIndex++) {
          timelineChildren.add(
            _TrackingActivityRow(
              event: events[eventIndex],
              isCurrent: eventIndex == currentEventIndex,
              eventKey: 'tracking-event-$index-$eventIndex',
            ),
          );
        }
      }
    }

    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        backgroundColor: _pageBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 52,
        leading: IconButton(
          onPressed: () => Navigator.maybePop(context),
          tooltip: 'Back',
          color: _ink,
          icon: const Icon(Icons.arrow_back_rounded, size: 22),
        ),
        titleSpacing: 0,
        title: const Text(
          'Tracking updates',
          style: TextStyle(
            color: _ink,
            fontSize: 18.5,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            _TrackingSummaryCard(
              presentation: presentation,
              stage: journey.stages[journey.currentIndex],
              totalSteps: journey.stages.length,
              currentIndex: journey.currentIndex,
              updatedAt: journey.lastUpdatedAt,
              progressValue: journey.progressValue,
              progressLabel: journey.progressLabel,
            ),
            const SizedBox(height: 24),
            _TimelineSectionHeader(totalSteps: journey.stages.length),
            const SizedBox(height: 12),
            Container(
              key: const ValueKey('tracking-timeline-card'),
              padding: const EdgeInsets.all(14),
              decoration: PrescriptionFlowTheme.card(
                color: _surface,
                borderColor: _border,
                radius: 20,
                shadow: false,
              ),
              child: Column(children: timelineChildren),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackingSummaryCard extends StatelessWidget {
  const _TrackingSummaryCard({
    required this.presentation,
    required this.stage,
    required this.totalSteps,
    required this.currentIndex,
    required this.updatedAt,
    this.progressValue,
    this.progressLabel,
  });

  final _OrderStatusPresentation presentation;
  final _TrackingStage stage;
  final int totalSteps;
  final int currentIndex;
  final DateTime updatedAt;
  final double? progressValue;
  final String? progressLabel;

  @override
  Widget build(BuildContext context) {
    final isComplete =
        !presentation.isCancelled && currentIndex == totalSteps - 1;
    final accent = presentation.isCancelled
        ? _danger
        : isComplete
        ? _success
        : _primary;
    final accentSurface = presentation.isCancelled
        ? const Color(0xFFFFECEB)
        : isComplete
        ? _successSoft
        : _primarySoft;
    final progress = progressValue ??
        (presentation.isCancelled ? 0.0 : (currentIndex + 1) / totalSteps);
    final stateLabel = presentation.isCancelled
        ? 'CANCELLED'
        : isComplete
        ? 'COMPLETED'
        : 'CURRENT STATUS';

    return Semantics(
      container: true,
      label: presentation.isCancelled
          ? '${presentation.title}. Booking closed.'
          : isComplete
          ? '${presentation.title}. All $totalSteps steps completed.'
          : '${presentation.title}. Step ${currentIndex + 1} of $totalSteps.',
      child: Container(
        key: const ValueKey('tracking-summary-card'),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: PrescriptionFlowTheme.card(
          color: _surface,
          borderColor: _border,
          radius: 20,
          shadow: false,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accentSurface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: presentation.isCancelled
                      ? Icon(Icons.cancel_outlined, color: accent, size: 22)
                      : isComplete
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: accent,
                          size: 23,
                        )
                      : TestifiedGlyph(type: stage.glyph, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stateLabel,
                        style: TextStyle(
                          color: accent,
                          fontSize: 10,
                          height: 1.2,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.55,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        presentation.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 18,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Text(
              presentation.description,
              style: const TextStyle(
                color: _text,
                fontSize: 12.5,
                height: 1.45,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Booking progress',
                  style: TextStyle(
                    color: _text,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  progressLabel ??
                      (presentation.isCancelled
                          ? 'Closed'
                          : '${currentIndex + 1} of $totalSteps milestones'),
                  style: TextStyle(
                    color: presentation.isCancelled ? _danger : _muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                color: accent,
                backgroundColor: _futureLine,
              ),
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Icon(Icons.access_time_rounded, color: _muted, size: 15),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Last updated ${_formatDateTime(updatedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 10.8,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineSectionHeader extends StatelessWidget {
  const _TimelineSectionHeader({required this.totalSteps});

  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Booking timeline',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 16.5,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Key milestones, with extra updates shown as they happen.',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 11.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: _border),
            ),
            child: Text(
              '$totalSteps milestones',
              style: const TextStyle(
                color: _text,
                fontSize: 10.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FullTimelineRow extends StatelessWidget {
  const _FullTimelineRow({
    required this.stage,
    required this.stepNumber,
    required this.isCompleted,
    required this.isCurrent,
    required this.isLast,
    required this.time,
    required this.events,
    required this.isCancelled,
  });

  final _TrackingStage stage;
  final int stepNumber;
  final bool isCompleted;
  final bool isCurrent;
  final bool isLast;
  final DateTime? time;
  final List<_TrackingEvent> events;
  final bool isCancelled;

  @override
  Widget build(BuildContext context) {
    final isFinalCompleted = isCurrent && isLast && !isCancelled;
    final markerColor = isCancelled
        ? _danger
        : isCurrent && !isFinalCompleted
        ? _primary
        : _success;
    final titleColor = isCurrent
        ? isCancelled
              ? _danger
              : _ink
        : isCompleted
        ? _ink
        : _muted;
    final latestEvent = events.isEmpty ? null : events.last;
    final latestMessage = latestEvent?.message.trim();
    final currentDescription = latestMessage == null || latestMessage.isEmpty
        ? stage.description
        : latestMessage;
    final detailTime = latestEvent?.time ?? time;
    final stateLabel = isCancelled
        ? 'Cancelled'
        : isFinalCompleted
        ? 'Done'
        : 'Current';
    final semanticState = isCurrent
        ? isFinalCompleted
              ? 'Completed'
              : stateLabel
        : isCompleted
        ? 'Completed'
        : 'Upcoming';

    return Semantics(
      container: true,
      label: 'Step $stepNumber, ${stage.title}, $semanticState',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 28,
              child: Column(
                children: [
                  if (isCompleted || isFinalCompleted)
                    const _CompletedMarker()
                  else if (isCancelled)
                    const _CancelledMarker()
                  else if (isCurrent)
                    _ActiveRippleMarker(color: markerColor)
                  else
                    _NumberedFutureMarker(number: stepNumber),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        decoration: BoxDecoration(
                          color: isCompleted || isFinalCompleted
                              ? _successLine
                              : _futureLine,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                key: isCurrent
                    ? const ValueKey('tracking-current-stage')
                    : ValueKey('tracking-stage-$stepNumber'),
                padding: isCurrent
                    ? const EdgeInsets.all(12)
                    : EdgeInsets.only(
                        top: 5,
                        bottom: isLast ? 5 : 18,
                      ),
                decoration: isCurrent
                    ? BoxDecoration(
                        color: isCancelled
                            ? const Color(0xFFFFF5F4)
                            : _primarySoft.withValues(alpha: .58),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isCancelled
                              ? const Color(0xFFF1C7C2)
                              : _primaryOutline,
                        ),
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            stage.title,
                            style: TextStyle(
                              color: titleColor,
                              fontSize: isCurrent ? 14.5 : 13.6,
                              height: 1.25,
                              fontWeight: isCurrent
                                  ? FontWeight.w800
                                  : isCompleted
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: markerColor.withValues(alpha: .10),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              stateLabel.toUpperCase(),
                              style: TextStyle(
                                color: markerColor,
                                fontSize: 9,
                                height: 1.1,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.35,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (isCurrent) ...[
                      const SizedBox(height: 6),
                      Text(
                        currentDescription,
                        style: const TextStyle(
                          color: _text,
                          fontSize: 11.8,
                          height: 1.42,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (detailTime != null) ...[
                        const SizedBox(height: 7),
                        _TimelineTimeLabel(time: detailTime),
                      ],
                    ] else if (isCompleted && detailTime != null) ...[
                      const SizedBox(height: 5),
                      _TimelineTimeLabel(time: detailTime),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackingActivityRow extends StatelessWidget {
  const _TrackingActivityRow({
    required this.event,
    required this.isCurrent,
    required this.eventKey,
  });

  final _TrackingEvent event;
  final bool isCurrent;
  final String eventKey;

  @override
  Widget build(BuildContext context) {
    final hasMessage = event.message.isNotEmpty &&
        event.message.toLowerCase() != event.title.toLowerCase();

    return Semantics(
      container: true,
      label: '${event.title}${hasMessage ? '. ${event.message}' : ''}${isCurrent ? '. Current update' : ''}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Center(
              child: Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 14),
                decoration: BoxDecoration(
                  color: isCurrent ? _primary : const Color(0xFFB8C4D3),
                  shape: BoxShape.circle,
                  border: isCurrent
                      ? Border.all(color: _primarySoft, width: 2)
                      : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              key: isCurrent
                  ? const ValueKey('tracking-current-stage')
                  : ValueKey(eventKey),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
              decoration: isCurrent
                  ? BoxDecoration(
                      color: _primarySoft.withValues(alpha: .52),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _primaryOutline),
                    )
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          event.title,
                          style: TextStyle(
                            color: isCurrent ? _ink : _text,
                            fontSize: 12.8,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isCurrent) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _primary.withValues(alpha: .10),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'CURRENT',
                            style: TextStyle(
                              color: _primary,
                              fontSize: 8.5,
                              height: 1.1,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (hasMessage) ...[
                    const SizedBox(height: 4),
                    Text(
                      event.message,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 11.2,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (event.time != null) ...[
                    const SizedBox(height: 6),
                    _TimelineTimeLabel(time: event.time!),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineTimeLabel extends StatelessWidget {
  const _TimelineTimeLabel({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.access_time_rounded, color: _muted, size: 13),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            _formatDateTime(time),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _muted,
              fontSize: 10.3,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Subtle animated ripple marker for the active timeline stage.
class _ActiveRippleMarker extends StatefulWidget {
  const _ActiveRippleMarker({this.color = _primary});

  final Color color;

  @override
  State<_ActiveRippleMarker> createState() => _ActiveRippleMarkerState();
}

class _ActiveRippleMarkerState extends State<_ActiveRippleMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _waveScale;
  late final Animation<double> _waveOpacity;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,

      // একবার wave + শেষে ছোট pause
      duration: const Duration(milliseconds: 2100),
    )..repeat();

    /*
      0%–72% সময়ের মধ্যে wave expand এবং disappear করবে।
      বাকি 28% সময় কোনো wave থাকবে না।
      এরপর পরের cycle শুরু হবে।
    */
    final waveCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOutCubic),
    );

    _waveScale = Tween<double>(begin: 0.55, end: 1.30).animate(waveCurve);

    _waveOpacity = Tween<double>(begin: 0.28, end: 0.0).animate(waveCurve);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return SizedBox(
      width: 28,
      height: 28,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!disableAnimations)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                // Wave শেষ হওয়ার পর pause phase-এ invisible থাকবে
                final isPausePhase = _controller.value > 0.72;

                if (isPausePhase) {
                  return const SizedBox.shrink();
                }

                return Transform.scale(
                  scale: _waveScale.value,
                  child: Opacity(
                    opacity: _waveOpacity.value,
                    child: Container(
                      width: 27,
                      height: 27,
                      decoration: BoxDecoration(
                        color: widget.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                );
              },
            ),

          // Main running dot
          Container(
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.20),
                  blurRadius: 7,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletedMarker extends StatelessWidget {
  const _CompletedMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 21,
      height: 21,
      decoration: const BoxDecoration(color: _success, shape: BoxShape.circle),
      child: const Icon(Icons.check_rounded, color: Colors.white, size: 14),
    );
  }
}

class _CancelledMarker extends StatelessWidget {
  const _CancelledMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 21,
      height: 21,
      decoration: const BoxDecoration(
        color: Color(0xFFFFECEB),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.close_rounded,
        color: _danger,
        size: 13,
      ),
    );
  }
}

class _NumberedFutureMarker extends StatelessWidget {
  const _NumberedFutureMarker({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: _surface,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        '$number',
        style: const TextStyle(
          color: _muted,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _PrescriptionPreview extends StatelessWidget {
  const _PrescriptionPreview({
    required this.signedUrlFuture,
    required this.heroTag,
  });

  final Future<String> signedUrlFuture;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: _surface,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(title: 'Prescription'),
          const SizedBox(height: 10),
          FutureBuilder<String>(
            future: signedUrlFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const _PrescriptionLoadingCard();
              }

              if (snapshot.hasError ||
                  snapshot.data == null ||
                  snapshot.data!.isEmpty) {
                return const _PrescriptionErrorCard();
              }

              final imageUrl = snapshot.data!;

              return Semantics(
                button: true,
                label: 'Open uploaded prescription preview',
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _FullScreenPrescriptionViewer(
                            imageUrl: imageUrl,
                            heroTag: heroTag,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 54,
                            height: 68,
                            child: Hero(
                              tag: heroTag,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(
                                  imageUrl,
                                  fit: BoxFit.cover,
                                  alignment: Alignment.topCenter,
                                  filterQuality: FilterQuality.high,
                                  loadingBuilder:
                                      (context, child, loadingProgress) {
                                        if (loadingProgress == null) {
                                          return child;
                                        }

                                        return const ColoredBox(
                                          color: PrescriptionFlowTheme
                                              .surfaceMuted,
                                          child: Center(
                                            child: SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                color: _primary,
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                  errorBuilder: (context, error, stackTrace) {
                                    return const _ImageError();
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 13),
                          const Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'View prescription',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _ink,
                                    fontSize: 14.2,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.lock_outline_rounded,
                                      color: _muted,
                                      size: 13,
                                    ),
                                    SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        'Private • Care team only',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: _muted,
                                          fontSize: 11.4,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: _muted,
                            size: 21,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PrescriptionLoadingCard extends StatelessWidget {
  const _PrescriptionLoadingCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 120,
      width: double.infinity,
      decoration: _surfaceDecoration(radius: 20),
      child: const Center(
        child: SizedBox(
          width: 25,
          height: 25,
          child: CircularProgressIndicator(color: _primary, strokeWidth: 2.3),
        ),
      ),
    );
  }
}

class _PrescriptionErrorCard extends StatelessWidget {
  const _PrescriptionErrorCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _surfaceDecoration(radius: 20),
      child: const Row(
        children: [
          Icon(Icons.image_not_supported_outlined, color: _muted, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Preview unavailable',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Reopen this order to refresh the secure file.',
                  style: TextStyle(color: _text, fontSize: 11.8, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageError extends StatelessWidget {
  const _ImageError();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: _pageBackground,
      child: Center(
        child: Icon(Icons.broken_image_outlined, color: _muted, size: 34),
      ),
    );
  }
}

class _FullScreenPrescriptionViewer extends StatelessWidget {
  const _FullScreenPrescriptionViewer({
    required this.imageUrl,
    required this.heroTag,
  });

  final String imageUrl;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    boundaryMargin: const EdgeInsets.all(80),
                    child: SizedBox(
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      child: Hero(
                        tag: heroTag,
                        child: Image.network(
                          imageUrl,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) {
                              return child;
                            }

                            return const Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.4,
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return const Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: Colors.white54,
                                size: 42,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            Positioned(
              top: 8,
              left: 8,
              child: Material(
                color: Colors.black.withValues(alpha: 0.55),
                shape: const CircleBorder(),
                child: IconButton(
                  onPressed: () => Navigator.maybePop(context),
                  tooltip: 'Back',
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrescriptionApprovalSection extends StatelessWidget {
  const _PrescriptionApprovalSection({
    required this.recommendations,
    required this.selectedIds,
    required this.onChanged,
  });

  final List<PrescriptionOrderTest> recommendations;
  final Set<String> selectedIds;
  final void Function(String testId, bool selected) onChanged;

  @override
  Widget build(BuildContext context) {
    final selectedTests = recommendations
        .where((item) => selectedIds.contains(item.test.id))
        .map((item) => item.test);
    final selectedMrpTotal = selectedTests.totalMrp;
    final selectedTotal = selectedTests.totalSellingPrice;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Review prescribed tests',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.28,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'You stay in control—uncheck anything you do not want.',
                    style: TextStyle(color: _text, fontSize: 12.3, height: 1.4),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: _primarySoft,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${selectedIds.length}/${recommendations.length}',
                style: const TextStyle(
                  color: _primary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _primarySoft,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _border),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TestifiedGlyph(type: TestifiedGlyphType.shield, size: 21),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Prepared from your prescription by a verified review agent. Confirm only after checking every test.',
                  style: TextStyle(
                    color: _text,
                    fontSize: 11.7,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 11),
        if (recommendations.isEmpty)
          const _ApprovalErrorCard()
        else
          for (var index = 0; index < recommendations.length; index++) ...[
            _ApprovalTestCard(
              recommendation: recommendations[index],
              selected: selectedIds.contains(recommendations[index].test.id),
              onChanged: (value) =>
                  onChanged(recommendations[index].test.id, value),
            ),
            if (index != recommendations.length - 1) const SizedBox(height: 9),
          ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: _quietSurfaceDecoration(radius: 18),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Selected tests total',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Final slots and collection are arranged after confirmation.',
                      style: TextStyle(
                        color: _text,
                        fontSize: 10.8,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 122,
                child: DiscountedPrice(
                  mrp: selectedMrpTotal,
                  sellingPrice: selectedTotal,
                  showMrpLabel: false,
                  mrpFontSize: 9.8,
                  priceFontSize: 19,
                  priceColor: _ink,
                  alignment: WrapAlignment.end,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ApprovalTestCard extends StatelessWidget {
  const _ApprovalTestCard({
    required this.recommendation,
    required this.selected,
    required this.onChanged,
  });

  final PrescriptionOrderTest recommendation;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final test = recommendation.test;
    final style = medicalTestCategoryStyle(test.category);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => onChanged(!selected),
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? style.accent : _border,
              width: selected ? 1.4 : 1,
            ),
            color: selected ? style.soft.withValues(alpha: .45) : Colors.white,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 74,
                child: MedicalTestArtwork(
                  test: test,
                  height: 84,
                  borderRadius: 14,
                  compact: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      test.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 13.8,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${test.sampleLabel}  •  ${test.reportLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    MedicalTestPrice(
                      test: test,
                      showMrpLabel: false,
                      mrpFontSize: 9.2,
                      priceFontSize: 14,
                      priceColor: _ink,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Checkbox(
                value: selected,
                onChanged: (value) => onChanged(value ?? false),
                activeColor: _primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApprovalLoadingCard extends StatelessWidget {
  const _ApprovalLoadingCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 210,
      decoration: _surfaceDecoration(radius: 22),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(strokeWidth: 2.4),
            SizedBox(height: 12),
            Text(
              'Loading your reviewed test list…',
              style: TextStyle(color: _text, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApprovalErrorCard extends StatelessWidget {
  const _ApprovalErrorCard({this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _surfaceDecoration(radius: 20),
      child: Column(
        children: [
          const Icon(Icons.error_outline_rounded, color: _danger, size: 30),
          const SizedBox(height: 8),
          const Text(
            'The reviewed tests could not be loaded.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CollectionDetailsSection extends StatelessWidget {
  const _CollectionDetailsSection({
    required this.order,
    required this.schedulingSlot,
    required this.onChooseSlot,
  });

  final Order order;
  final bool schedulingSlot;
  final VoidCallback onChooseSlot;

  @override
  Widget build(BuildContext context) {
    final hasSlotRow =
        order.collectionSlot != null || order.isDirectTestBooking;
    final hasAddress =
        !order.isLabVisit &&
        order.patientLocationAddress?.trim().isNotEmpty == true;

    return Container(
      key: const ValueKey('collection-details-card'),
      width: double.infinity,
      color: _surface,
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _SectionTitle(
              title: 'Collection details',
              trailing: order.isLabVisit ? 'Lab visit' : 'Home collection',
            ),
          ),
          const SizedBox(height: 4),
          if (hasSlotRow)
            _CollectionSlotRow(
              order: order,
              schedulingSlot: schedulingSlot,
              onChooseSlot: onChooseSlot,
            ),
          if (hasSlotRow && hasAddress)
            const Divider(
              height: 1,
              indent: 68,
              endIndent: 16,
              color: _border,
            ),
          if (hasAddress) _CollectionAddressRow(order: order),
        ],
      ),
    );
  }
}

class _CollectionSlotRow extends StatelessWidget {
  const _CollectionSlotRow({
    required this.order,
    required this.schedulingSlot,
    required this.onChooseSlot,
  });

  final Order order;
  final bool schedulingSlot;
  final VoidCallback onChooseSlot;

  @override
  Widget build(BuildContext context) {
    final slot = order.collectionSlot;
    final isCancelled = order.isCancelled;
    final interactive = slot == null && !schedulingSlot && !isCancelled;
    final title = order.isLabVisit
        ? 'Lab appointment slot'
        : 'Sample collection slot';
    final accent = isCancelled
        ? _muted
        : slot == null
        ? PrescriptionFlowTheme.warning
        : _success;
    final accentSurface = isCancelled
        ? PrescriptionFlowTheme.surfaceMuted
        : slot == null
        ? PrescriptionFlowTheme.warningContainer
        : _successSoft;

    return Semantics(
      button: interactive,
      label: slot == null ? '$title not selected' : '$title ${slot.fullLabel}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: interactive ? onChooseSlot : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accentSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const TestifiedGlyph(
                    type: TestifiedGlyphType.calendar,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 11.2,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        slot?.dateLabel ??
                            'Choose a day and a two-hour collection window.',
                        style: TextStyle(
                          color: slot == null ? _text : _ink,
                          fontSize: slot == null ? 12.2 : 13.6,
                          height: 1.3,
                          fontWeight: slot == null
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                      if (slot != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          slot.timeLabel,
                          style: TextStyle(
                            color: accent,
                            fontSize: 12.2,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (schedulingSlot)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (slot == null && !isCancelled)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Choose',
                      style: TextStyle(
                        color: _primary,
                        fontSize: 11.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (slot != null && !isCancelled)
                  Icon(
                    Icons.check_circle_rounded,
                    color: accent,
                    size: 19,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionAddressRow extends StatelessWidget {
  const _CollectionAddressRow({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final readableAddress = stripLocationCodes(
      order.patientLocationAddress ?? '',
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const TestifiedGlyph(
              type: TestifiedGlyphType.location,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Collection address',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 11.2,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  readableAddress.isEmpty
                      ? 'Saved collection area'
                      : readableAddress,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ApprovalBottomBar extends StatelessWidget {
  const _ApprovalBottomBar({
    required this.selectedCount,
    required this.totalCount,
    required this.confirming,
    required this.onConfirm,
  });

  final int selectedCount;
  final int totalCount;
  final bool confirming;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _border)),
          boxShadow: [
            BoxShadow(
              color: Color(0x10121B31),
              blurRadius: 18,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$selectedCount of $totalCount selected',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Nothing is booked without your approval',
                    style: TextStyle(
                      color: _text,
                      fontSize: 10.8,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: confirming || selectedCount == 0 ? null : onConfirm,
                icon: confirming
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline_rounded, size: 19),
                label: Text(confirming ? 'Opening…' : 'Choose slot & confirm'),
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFamily: AppTheme.fontFamily,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentBottomBar extends StatelessWidget {
  const _PaymentBottomBar({
    required this.amount,
    required this.paying,
    required this.onPay,
  });

  final double amount;
  final bool paying;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _border)),
          boxShadow: [
            BoxShadow(
              color: Color(0x10121B31),
              blurRadius: 18,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppHelpers.formatCurrency(amount),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'UPI, cards, net banking or wallets',
                    style: TextStyle(
                      color: _text,
                      fontSize: 10.8,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: paying ? null : onPay,
                icon: paying
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.lock_outline_rounded, size: 19),
                label: Text(paying ? 'Opening…' : 'Pay securely'),
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFamily: AppTheme.fontFamily,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TestListSection extends StatelessWidget {
  const _TestListSection({
    required this.tests,
    required this.isDirectBooking,
  });

  final List<String> tests;
  final bool isDirectBooking;

  @override
  Widget build(BuildContext context) {
    if (tests.isEmpty) return const SizedBox.shrink();

    return Container(
      key: const ValueKey('booked-tests-card'),
      width: double.infinity,
      color: _surface,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            title: isDirectBooking
                ? tests.length == 1
                      ? 'Booked test'
                      : 'Booked tests'
                : 'Selected tests',
            trailing: tests.length > 1
                ? '${tests.length} tests'
                : isDirectBooking
                ? null
                : 'Prescribed',
          ),
          const SizedBox(height: 12),
          ...List.generate(tests.length, (index) {
            final test = tests[index];

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _OrderTestArtwork(testName: test),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          test,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 14.4,
                            height: 1.28,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (index != tests.length - 1) ...[
                  const SizedBox(height: 8),
                  const Divider(height: 1, indent: 56, color: _border),
                  const SizedBox(height: 8),
                ],
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _OrderTestArtwork extends StatelessWidget {
  const _OrderTestArtwork({required this.testName});

  final String testName;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: MedicalCategoryIllustration(category: testName, color: _primary),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: _ink,
              fontSize: 13.5,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.1,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Text(
            trailing!,
            style: const TextStyle(
              color: _muted,
              fontSize: 11.6,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

class _TrackingStage {
  const _TrackingStage({
    required this.title,
    required this.shortTitle,
    required this.description,
    required this.futureDescription,
    required this.glyph,
  });

  final String title;
  final String shortTitle;
  final String description;
  final String futureDescription;
  final TestifiedGlyphType glyph;
}

const List<_TrackingStage> _trackingStages = [
  _TrackingStage(
    title: 'Prescription received',
    shortTitle: 'Received',
    description: 'Your prescription is safely uploaded.',
    futureDescription: 'Your prescription will appear here after it is sent.',
    glyph: TestifiedGlyphType.prescription,
  ),
  _TrackingStage(
    title: 'Medical review',
    shortTitle: 'Review',
    description: 'The medical team is mapping the prescribed tests.',
    futureDescription:
        'A verified team member will map the tests from your prescription.',
    glyph: TestifiedGlyphType.lab,
  ),
  _TrackingStage(
    title: 'Your approval',
    shortTitle: 'Approve',
    description: 'Review every mapped test before confirming the booking.',
    futureDescription:
        'You’ll approve the mapped tests before anything is booked.',
    glyph: TestifiedGlyphType.checklist,
  ),
  _TrackingStage(
    title: 'Collection scheduled',
    shortTitle: 'Scheduled',
    description: 'Your selected collection slot is confirmed.',
    futureDescription:
        'Choose a collection slot while confirming the prepared tests.',
    glyph: TestifiedGlyphType.calendar,
  ),
  _TrackingStage(
    title: 'Agent on the way',
    shortTitle: 'On the way',
    description: 'Your collection agent is travelling to your location.',
    futureDescription:
        'The agent will update you after leaving for collection.',
    glyph: TestifiedGlyphType.route,
  ),
  _TrackingStage(
    title: 'Sample collected',
    shortTitle: 'Collected',
    description: 'Your sample has been collected successfully.',
    futureDescription: 'The agent will confirm after collecting your sample.',
    glyph: TestifiedGlyphType.collection,
  ),
  _TrackingStage(
    title: 'Sample at lab',
    shortTitle: 'At lab',
    description: 'Your sample has reached the diagnostic lab.',
    futureDescription: 'The lab will confirm when it receives your sample.',
    glyph: TestifiedGlyphType.labBuilding,
  ),
  _TrackingStage(
    title: 'Sample processing',
    shortTitle: 'Processing',
    description: 'The diagnostic lab is processing your sample.',
    futureDescription: 'Testing begins after the lab receives your sample.',
    glyph: TestifiedGlyphType.science,
  ),
  _TrackingStage(
    title: 'Report ready',
    shortTitle: 'Ready',
    description: 'Your diagnostic report is ready.',
    futureDescription: 'You’ll be notified as soon as the report is ready.',
    glyph: TestifiedGlyphType.cases,
  ),
  _TrackingStage(
    title: 'Report on the way',
    shortTitle: 'Delivery',
    description: 'Your agent is travelling to deliver the report.',
    futureDescription: 'The agent will update you before report delivery.',
    glyph: TestifiedGlyphType.delivery,
  ),
  _TrackingStage(
    title: 'Report delivered',
    shortTitle: 'Delivered',
    description: 'Your diagnostic report has been delivered.',
    futureDescription: 'Delivery confirmation will appear here.',
    glyph: TestifiedGlyphType.verified,
  ),
];

const List<_TrackingStage> _directTrackingStages = [
  _TrackingStage(
    title: 'Collection scheduled',
    shortTitle: 'Scheduled',
    description: 'Your test and selected appointment slot are confirmed.',
    futureDescription: 'Choose an appointment slot to finish booking.',
    glyph: TestifiedGlyphType.calendar,
  ),
  _TrackingStage(
    title: 'Agent assigned',
    shortTitle: 'Assigned',
    description: 'A verified agent has accepted your booking.',
    futureDescription: 'A verified agent will accept your scheduled booking.',
    glyph: TestifiedGlyphType.badgeId,
  ),
  _TrackingStage(
    title: 'Agent on the way',
    shortTitle: 'On the way',
    description: 'Your collection agent is travelling to your location.',
    futureDescription:
        'The agent will update you after leaving for collection.',
    glyph: TestifiedGlyphType.route,
  ),
  _TrackingStage(
    title: 'Sample collected',
    shortTitle: 'Collected',
    description: 'Your sample has been collected successfully.',
    futureDescription: 'The agent will confirm after collecting your sample.',
    glyph: TestifiedGlyphType.collection,
  ),
  _TrackingStage(
    title: 'Sample at lab',
    shortTitle: 'At lab',
    description: 'Your sample has reached the diagnostic lab.',
    futureDescription: 'The lab will confirm when it receives your sample.',
    glyph: TestifiedGlyphType.labBuilding,
  ),
  _TrackingStage(
    title: 'Sample processing',
    shortTitle: 'Processing',
    description: 'The diagnostic lab is processing your sample.',
    futureDescription: 'Testing begins after the lab receives your sample.',
    glyph: TestifiedGlyphType.science,
  ),
  _TrackingStage(
    title: 'Report ready',
    shortTitle: 'Ready',
    description: 'Your diagnostic report is ready.',
    futureDescription: 'You’ll be notified as soon as the report is ready.',
    glyph: TestifiedGlyphType.cases,
  ),
  _TrackingStage(
    title: 'Report on the way',
    shortTitle: 'Delivery',
    description: 'Your agent is travelling to deliver the report.',
    futureDescription: 'The agent will update you before report delivery.',
    glyph: TestifiedGlyphType.delivery,
  ),
  _TrackingStage(
    title: 'Report delivered',
    shortTitle: 'Delivered',
    description: 'Your diagnostic report has been delivered.',
    futureDescription: 'Delivery confirmation will appear here.',
    glyph: TestifiedGlyphType.verified,
  ),
];

const List<_TrackingStage> _prescriptionLabTrackingStages = [
  _TrackingStage(
    title: 'Prescription received',
    shortTitle: 'Received',
    description: 'Your prescription is safely uploaded.',
    futureDescription: 'Your prescription will appear here after it is sent.',
    glyph: TestifiedGlyphType.prescription,
  ),
  _TrackingStage(
    title: 'Medical review',
    shortTitle: 'Review',
    description: 'The medical team is mapping the prescribed tests.',
    futureDescription:
        'A verified team member will map the tests from your prescription.',
    glyph: TestifiedGlyphType.lab,
  ),
  _TrackingStage(
    title: 'Your approval',
    shortTitle: 'Approve',
    description: 'Review every mapped test before confirming the booking.',
    futureDescription:
        'You’ll approve the mapped tests before anything is booked.',
    glyph: TestifiedGlyphType.checklist,
  ),
  _TrackingStage(
    title: 'Lab appointment scheduled',
    shortTitle: 'Scheduled',
    description: 'Your selected lab appointment slot is confirmed.',
    futureDescription:
        'Choose a lab appointment while confirming the prepared tests.',
    glyph: TestifiedGlyphType.calendar,
  ),
  _TrackingStage(
    title: 'Agent assigned',
    shortTitle: 'Assigned',
    description: 'A verified agent has accepted your appointment.',
    futureDescription: 'A verified agent will accept your appointment.',
    glyph: TestifiedGlyphType.badgeId,
  ),
  _TrackingStage(
    title: 'Sample at lab',
    shortTitle: 'At lab',
    description: 'The diagnostic lab has received your sample.',
    futureDescription: 'The lab will confirm after receiving your sample.',
    glyph: TestifiedGlyphType.labBuilding,
  ),
  _TrackingStage(
    title: 'Sample processing',
    shortTitle: 'Processing',
    description: 'The diagnostic lab is processing your sample.',
    futureDescription: 'Testing begins after the lab receives your sample.',
    glyph: TestifiedGlyphType.science,
  ),
  _TrackingStage(
    title: 'Report ready',
    shortTitle: 'Ready',
    description: 'Your diagnostic report is ready.',
    futureDescription: 'You’ll be notified as soon as the report is ready.',
    glyph: TestifiedGlyphType.cases,
  ),
  _TrackingStage(
    title: 'Report on the way',
    shortTitle: 'Delivery',
    description: 'Your agent is travelling to deliver the report.',
    futureDescription: 'The agent will update you before report delivery.',
    glyph: TestifiedGlyphType.delivery,
  ),
  _TrackingStage(
    title: 'Report delivered',
    shortTitle: 'Delivered',
    description: 'Your diagnostic report has been delivered.',
    futureDescription: 'Delivery confirmation will appear here.',
    glyph: TestifiedGlyphType.verified,
  ),
];

const List<_TrackingStage> _directLabTrackingStages = [
  _TrackingStage(
    title: 'Lab appointment scheduled',
    shortTitle: 'Scheduled',
    description: 'Your test and selected lab appointment are confirmed.',
    futureDescription: 'Choose a lab appointment slot to finish booking.',
    glyph: TestifiedGlyphType.calendar,
  ),
  _TrackingStage(
    title: 'Agent assigned',
    shortTitle: 'Assigned',
    description: 'A verified agent has accepted your appointment.',
    futureDescription: 'A verified agent will accept your appointment.',
    glyph: TestifiedGlyphType.badgeId,
  ),
  _TrackingStage(
    title: 'Sample at lab',
    shortTitle: 'At lab',
    description: 'The diagnostic lab has received your sample.',
    futureDescription: 'The lab will confirm after receiving your sample.',
    glyph: TestifiedGlyphType.labBuilding,
  ),
  _TrackingStage(
    title: 'Sample processing',
    shortTitle: 'Processing',
    description: 'The diagnostic lab is processing your sample.',
    futureDescription: 'Testing begins after the lab receives your sample.',
    glyph: TestifiedGlyphType.science,
  ),
  _TrackingStage(
    title: 'Report ready',
    shortTitle: 'Ready',
    description: 'Your diagnostic report is ready.',
    futureDescription: 'You’ll be notified as soon as the report is ready.',
    glyph: TestifiedGlyphType.cases,
  ),
  _TrackingStage(
    title: 'Report on the way',
    shortTitle: 'Delivery',
    description: 'Your agent is travelling to deliver the report.',
    futureDescription: 'The agent will update you before report delivery.',
    glyph: TestifiedGlyphType.delivery,
  ),
  _TrackingStage(
    title: 'Report delivered',
    shortTitle: 'Delivered',
    description: 'Your diagnostic report has been delivered.',
    futureDescription: 'Delivery confirmation will appear here.',
    glyph: TestifiedGlyphType.verified,
  ),
];

List<_TrackingStage> _trackingStagesFor(Order order) {
  if (order.isDirectTestBooking) {
    return order.isLabVisit ? _directLabTrackingStages : _directTrackingStages;
  }
  return order.isLabVisit ? _prescriptionLabTrackingStages : _trackingStages;
}

class _TrackingEvent {
  const _TrackingEvent({
    required this.title,
    required this.status,
    required this.message,
    required this.time,
  });

  final String title;
  final String status;
  final String message;
  final DateTime? time;
}

class _TrackingPlacement {
  const _TrackingPlacement({
    this.milestoneIndex,
    this.gapIndex,
    required this.progressMilestoneIndex,
  });

  final int? milestoneIndex;
  final int? gapIndex;
  final int progressMilestoneIndex;
}

class _TrackingJourney {
  const _TrackingJourney({
    required this.stages,
    required this.currentIndex,
    required this.currentGap,
    required this.currentStatus,
    required this.eventsByGap,
    required this.stageTimes,
    required this.lastUpdatedAt,
    required this.progressValue,
    required this.progressLabel,
  });

  final List<_TrackingStage> stages;
  final int currentIndex;
  final int? currentGap;
  final String currentStatus;
  final Map<int, List<_TrackingEvent>> eventsByGap;
  final Map<int, DateTime> stageTimes;
  final DateTime lastUpdatedAt;
  final double progressValue;
  final String progressLabel;

  bool isMilestoneCompleted(int index) {
    if (currentGap != null) return index <= currentIndex;
    return index < currentIndex;
  }
}

List<_TrackingStage> _trackingJourneyStagesFor(
  Order order, {
  required bool isScheduled,
}) {
  final scheduledTitle = order.isLabVisit
      ? 'Lab appointment scheduled'
      : 'Collection scheduled';
  final scheduledDescription = isScheduled
      ? order.isLabVisit
            ? 'Your selected lab appointment is confirmed.'
            : 'Your selected collection slot is confirmed.'
      : 'Your booking is being prepared. We’ll confirm the collection slot once it is ready.';

  return [
    _TrackingStage(
      title: scheduledTitle,
      shortTitle: 'Scheduled',
      description: scheduledDescription,
      futureDescription: 'Your appointment details will appear here once confirmed.',
      glyph: TestifiedGlyphType.calendar,
    ),
    _TrackingStage(
      title: order.isLabVisit ? 'Sample received at lab' : 'Sample collected',
      shortTitle: order.isLabVisit ? 'Received' : 'Collected',
      description: order.isLabVisit
          ? 'The diagnostic lab has received your sample.'
          : 'Your sample has been collected successfully.',
      futureDescription: order.isLabVisit
          ? 'This step will update when the lab receives your sample.'
          : 'This step will update when the collection is complete.',
      glyph: order.isLabVisit
          ? TestifiedGlyphType.labBuilding
          : TestifiedGlyphType.collection,
    ),
    const _TrackingStage(
      title: 'Sample processed',
      shortTitle: 'Processed',
      description: 'The diagnostic lab has completed processing your sample.',
      futureDescription: 'The lab will update this step when testing is complete.',
      glyph: TestifiedGlyphType.science,
    ),
    const _TrackingStage(
      title: 'Report delivered',
      shortTitle: 'Delivered',
      description: 'Your diagnostic report has been delivered successfully.',
      futureDescription: 'Your report will appear here after delivery.',
      glyph: TestifiedGlyphType.verified,
    ),
  ];
}

_TrackingPlacement? _trackingPlacementForStatus(
  String rawStatus, {
  bool labVisit = false,
}) {
  switch (_normalizeStatus(rawStatus)) {
    case 'booking_confirmed':
    case 'confirmed':
      return const _TrackingPlacement(
        milestoneIndex: 0,
        progressMilestoneIndex: 0,
      );

    case 'assigned':
    case 'assigned_agent':
    case 'agent_assigned':
    case 'collection_agent_assigned':
    case 'agent_out_for_collection':
    case 'out_for_collection':
    case 'executive_on_the_way':
      return const _TrackingPlacement(
        gapIndex: 0,
        progressMilestoneIndex: 0,
      );

    case 'sample_collected':
    case 'collected':
      return const _TrackingPlacement(
        milestoneIndex: 1,
        progressMilestoneIndex: 1,
      );

    case 'sample_received_at_lab':
      return labVisit
          ? const _TrackingPlacement(
              milestoneIndex: 1,
              progressMilestoneIndex: 1,
            )
          : const _TrackingPlacement(
              gapIndex: 1,
              progressMilestoneIndex: 1,
            );

    case 'sample_out_for_testing':
    case 'sample_in_transit':
    case 'sample_processing':
    case 'sample_testing':
    case 'testing':
    case 'lab_testing':
      return const _TrackingPlacement(
        gapIndex: 1,
        progressMilestoneIndex: 1,
      );

    case 'sample_processed':
      return const _TrackingPlacement(
        milestoneIndex: 2,
        progressMilestoneIndex: 2,
      );

    case 'report_preparing':
    case 'report_in_making':
    case 'report_ready':
    case 'reports_ready':
    case 'report_out_for_delivery':
      return const _TrackingPlacement(
        gapIndex: 2,
        progressMilestoneIndex: 2,
      );

    case 'report_delivered':
    case 'completed':
      return const _TrackingPlacement(
        milestoneIndex: 3,
        progressMilestoneIndex: 3,
      );

    default:
      return null;
  }
}

String? _trackingActivityTitle(String rawStatus) {
  switch (_normalizeStatus(rawStatus)) {
    case 'assigned':
    case 'assigned_agent':
    case 'agent_assigned':
    case 'collection_agent_assigned':
      return 'Agent assigned';
    case 'agent_out_for_collection':
    case 'out_for_collection':
    case 'executive_on_the_way':
      return 'Agent on the way';
    case 'sample_out_for_testing':
    case 'sample_in_transit':
      return 'Sample in transit to lab';
    case 'sample_received_at_lab':
      return 'Sample received at lab';
    case 'sample_processing':
    case 'sample_testing':
    case 'testing':
    case 'lab_testing':
      return 'Testing in progress';
    case 'report_preparing':
    case 'report_in_making':
      return 'Report being prepared';
    case 'report_ready':
    case 'reports_ready':
      return 'Report ready';
    case 'report_out_for_delivery':
      return 'Report on the way';
    default:
      return null;
  }
}

_TrackingJourney _buildTrackingJourney(Order order) {
  final currentStatus = _normalizeStatus(order.status);
  final isCancelled =
      currentStatus == 'cancelled' || currentStatus == 'canceled';
  final currentPlacement = _trackingPlacementForStatus(
    currentStatus,
    labVisit: order.isLabVisit,
  );
  final currentIndex = isCancelled
      ? 0
      : (currentPlacement?.progressMilestoneIndex ?? 0).clamp(0, 3).toInt();
  final currentGap = isCancelled ? null : currentPlacement?.gapIndex;
  final isScheduled = !isCancelled &&
      (currentPlacement != null ||
          order.timeline.any((entry) {
            return _trackingPlacementForStatus(
                  entry['status']?.toString() ?? '',
                  labVisit: order.isLabVisit,
                ) !=
                null;
          }));

  final stages = _trackingJourneyStagesFor(
    order,
    isScheduled: isScheduled,
  );
  final eventsByGap = <int, List<_TrackingEvent>>{};
  final stageTimes = <int, DateTime>{};
  if (order.collectionSlotBookedAt != null) {
    stageTimes[0] = order.collectionSlotBookedAt!;
  } else if (order.userConfirmedAt != null) {
    stageTimes[0] = order.userConfirmedAt!;
  }

  final timelineEntries = order.timeline
      .map((entry) => Map<String, dynamic>.from(entry))
      .toList();
  final currentStatusIsRecorded = timelineEntries.any(
    (entry) =>
        _normalizeStatus(entry['status']?.toString() ?? '') == currentStatus,
  );
  if (currentStatus.isNotEmpty && !currentStatusIsRecorded) {
    timelineEntries.add({
      'status': currentStatus,
      'message': '',
      'timestamp': null,
    });
  }

  timelineEntries.sort((a, b) {
    final aTime = _parseTimelineTime(a['timestamp']);
    final bTime = _parseTimelineTime(b['timestamp']);
    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    return aTime.compareTo(bTime);
  });

  DateTime? lastUpdatedAt;
  for (final entry in timelineEntries) {
    final status = _normalizeStatus(entry['status']?.toString() ?? '');
    final placement = _trackingPlacementForStatus(
      status,
      labVisit: order.isLabVisit,
    );
    if (placement == null) continue;

    final time = _parseTimelineTime(entry['timestamp']);
    if (time != null &&
        (lastUpdatedAt == null || time.isAfter(lastUpdatedAt))) {
      lastUpdatedAt = time;
    }

    if (placement.milestoneIndex != null && time != null) {
      stageTimes.putIfAbsent(placement.milestoneIndex!, () => time);
    }

    final gapIndex = placement.gapIndex;
    if (gapIndex != null) {
      final title = _trackingActivityTitle(status);
      if (title == null) continue;
      final message = entry['message']?.toString().trim() ?? '';
      eventsByGap.putIfAbsent(gapIndex, () => <_TrackingEvent>[]);
      eventsByGap[gapIndex]!.add(
        _TrackingEvent(
          title: title,
          status: status,
          message: message,
          time: time,
        ),
      );

      if (gapIndex == 2 && time != null) {
        stageTimes.putIfAbsent(2, () => time);
      }
    }
  }

  for (final events in eventsByGap.values) {
    events.sort((a, b) {
      if (a.time == null && b.time == null) return 0;
      if (a.time == null) return 1;
      if (b.time == null) return -1;
      return a.time!.compareTo(b.time!);
    });
  }

  final progressValue = isCancelled
      ? 0.0
      : isScheduled
      ? (currentIndex + 1) / stages.length
      : 0.0;
  final progressLabel = isCancelled
      ? 'Closed'
      : !isScheduled
      ? 'Not scheduled yet'
      : '${currentIndex + 1} of ${stages.length} milestones';

  return _TrackingJourney(
    stages: stages,
    currentIndex: currentIndex,
    currentGap: currentGap,
    currentStatus: currentStatus,
    eventsByGap: eventsByGap,
    stageTimes: stageTimes,
    lastUpdatedAt: lastUpdatedAt ?? stageTimes[currentIndex] ?? order.createdAt,
    progressValue: progressValue,
    progressLabel: progressLabel,
  );
}

class _OrderStatusPresentation {
  const _OrderStatusPresentation({
    required this.title,
    required this.description,
    required this.stageIndex,
    this.isCancelled = false,
  });

  final String title;
  final String description;
  final int stageIndex;
  final bool isCancelled;
}

_OrderStatusPresentation _presentationForOrder(Order order) {
  final base = _presentationFor(
    order.status,
    directBooking: order.isDirectTestBooking,
    labVisit: order.isLabVisit,
  );

  if (_normalizeStatus(order.status) != 'payment_pending') return base;

  switch (order.paymentStatus) {
    case 'authorized':
      return _OrderStatusPresentation(
        title: 'Verifying your payment',
        description:
            'Your payment is being verified. This page will update automatically.',
        stageIndex: base.stageIndex,
      );
    case 'failed':
      return _OrderStatusPresentation(
        title: 'Payment was not completed',
        description:
            'Your tests and appointment are still saved. Try the payment again when you are ready.',
        stageIndex: base.stageIndex,
      );
    default:
      return base;
  }
}

_OrderStatusPresentation _presentationFor(
  String rawStatus, {
  bool directBooking = false,
  bool labVisit = false,
}) {
  if (directBooking) {
    return _directPresentationFor(rawStatus, labVisit: labVisit);
  }

  final status = _normalizeStatus(rawStatus);
  if (labVisit) {
    final labPresentation = _prescriptionLabPresentationFor(status);
    if (labPresentation != null) return labPresentation;
  }

  switch (status) {
    case 'payment_pending':
    case 'payment_failed':
      return const _OrderStatusPresentation(
        title: 'Payment needed to confirm',
        description:
            'Your tests and appointment are saved. Pay securely to confirm this booking.',
        stageIndex: 2,
      );

    case 'uploaded':
    case 'prescription_uploaded':
      return const _OrderStatusPresentation(
        title: 'Prescription received',
        description:
            'Uploaded safely. We’ll prepare the test list for your approval.',
        stageIndex: 0,
      );

    case 'reviewing':
    case 'under_review':
    case 'processing':
    case 'prescription_reviewing':
    case 'prescription_processing':
      return const _OrderStatusPresentation(
        title: 'Medical review underway',
        description:
            'A verified team member is mapping the prescribed tests for you to review.',
        stageIndex: 1,
      );

    case 'processed':
    case 'test_list_prepared':
    case 'tests_prepared':
    case 'awaiting_user_approval':
      return const _OrderStatusPresentation(
        title: 'Your test list is ready',
        description:
            'Review every mapped test and approve only what you want to book.',
        stageIndex: 2,
      );

    case 'booking_confirmed':
    case 'confirmed':
    case 'assigned':
    case 'assigned_agent':
    case 'agent_assigned':
    case 'collection_agent_assigned':
    case 'agent_out_for_collection':
    case 'out_for_collection':
    case 'executive_on_the_way':
    case 'sample_collected':
    case 'collected':
      return _collectionPresentation(status);

    case 'sample_out_for_testing':
    case 'sample_in_transit':
    case 'sample_received_at_lab':
    case 'sample_processing':
    case 'sample_testing':
    case 'testing':
    case 'sample_processed':
    case 'report_preparing':
    case 'report_in_making':
      return _labPresentation(status);

    case 'report_ready':
      return const _OrderStatusPresentation(
        title: 'Your report is ready',
        description: 'Your diagnostic report is ready.',
        stageIndex: 8,
      );

    case 'report_out_for_delivery':
      return const _OrderStatusPresentation(
        title: 'Your report is on the way',
        description:
            'Your agent is travelling to your location with the report.',
        stageIndex: 9,
      );

    case 'report_delivered':
    case 'completed':
      return const _OrderStatusPresentation(
        title: 'Report delivered',
        description: 'Your diagnostic report has been delivered successfully.',
        stageIndex: 10,
      );

    case 'cancelled':
    case 'canceled':
      return const _OrderStatusPresentation(
        title: 'Order cancelled',
        description:
            'This order has been cancelled. Contact support if you need assistance.',
        stageIndex: 0,
        isCancelled: true,
      );

    default:
      return const _OrderStatusPresentation(
        title: 'Order in progress',
        description: 'We’ll update this page when the status changes.',
        stageIndex: 0,
      );
  }
}

_OrderStatusPresentation _directPresentationFor(
  String rawStatus, {
  bool labVisit = false,
}) {
  final status = _normalizeStatus(rawStatus);
  if (labVisit) {
    final labPresentation = _directLabPresentationFor(status);
    if (labPresentation != null) return labPresentation;
  }

  switch (status) {
    case 'payment_pending':
    case 'payment_failed':
      return const _OrderStatusPresentation(
        title: 'Payment needed to confirm',
        description:
            'Your tests and appointment are saved. Pay securely to confirm this booking.',
        stageIndex: 0,
      );

    case 'booking_requested':
    case 'uploaded':
    case 'processing':
      return const _OrderStatusPresentation(
        title: 'Choose your appointment slot',
        description:
            'Your selected tests are saved. Choose a slot to finish booking.',
        stageIndex: 0,
      );

    case 'booking_confirmed':
    case 'confirmed':
      return const _OrderStatusPresentation(
        title: 'Collection scheduled',
        description: 'Your tests and selected appointment slot are confirmed.',
        stageIndex: 0,
      );

    case 'assigned':
    case 'assigned_agent':
    case 'agent_assigned':
    case 'collection_agent_assigned':
      return const _OrderStatusPresentation(
        title: 'Collection executive assigned',
        description:
            'A collection executive has been assigned for your sample.',
        stageIndex: 1,
      );

    case 'agent_out_for_collection':
    case 'out_for_collection':
    case 'executive_on_the_way':
      return const _OrderStatusPresentation(
        title: 'Executive is on the way',
        description:
            'Your collection executive is travelling to your selected address.',
        stageIndex: 2,
      );

    case 'sample_collected':
    case 'collected':
      return const _OrderStatusPresentation(
        title: 'Sample collected',
        description: 'Your sample has been collected and is going to the lab.',
        stageIndex: 3,
      );

    case 'sample_out_for_testing':
    case 'sample_in_transit':
      return const _OrderStatusPresentation(
        title: 'Sample on the way to lab',
        description: 'Your sample is being transported to the diagnostic lab.',
        stageIndex: 3,
      );

    case 'sample_received_at_lab':
      return const _OrderStatusPresentation(
        title: 'Sample received at lab',
        description: 'Your sample has reached the lab for testing.',
        stageIndex: 4,
      );

    case 'sample_processing':
    case 'sample_testing':
    case 'testing':
      return const _OrderStatusPresentation(
        title: 'Sample under testing',
        description: 'Your sample is currently being processed by the lab.',
        stageIndex: 5,
      );

    case 'sample_processed':
    case 'report_preparing':
    case 'report_in_making':
      return const _OrderStatusPresentation(
        title: 'Report being prepared',
        description: 'Testing is complete and your report is being prepared.',
        stageIndex: 5,
      );

    case 'report_ready':
      return const _OrderStatusPresentation(
        title: 'Your report is ready',
        description: 'Your diagnostic report is ready.',
        stageIndex: 6,
      );

    case 'report_out_for_delivery':
      return const _OrderStatusPresentation(
        title: 'Your report is on the way',
        description:
            'Your agent is travelling to your location with the report.',
        stageIndex: 7,
      );

    case 'report_delivered':
    case 'completed':
      return const _OrderStatusPresentation(
        title: 'Report delivered',
        description: 'Your diagnostic report has been delivered successfully.',
        stageIndex: 8,
      );

    case 'cancelled':
    case 'canceled':
      return const _OrderStatusPresentation(
        title: 'Booking cancelled',
        description:
            'This booking has been cancelled. Contact support if you need help.',
        stageIndex: 0,
        isCancelled: true,
      );

    default:
      return const _OrderStatusPresentation(
        title: 'Booking in progress',
        description: 'We’ll update this page when the status changes.',
        stageIndex: 0,
      );
  }
}

_OrderStatusPresentation? _prescriptionLabPresentationFor(String status) {
  switch (status) {
    case 'booking_confirmed':
    case 'confirmed':
      return const _OrderStatusPresentation(
        title: 'Lab appointment scheduled',
        description:
            'Your tests and selected lab appointment slot are confirmed.',
        stageIndex: 3,
      );

    case 'assigned':
    case 'assigned_agent':
    case 'agent_assigned':
    case 'collection_agent_assigned':
      return const _OrderStatusPresentation(
        title: 'Agent assigned',
        description: 'A verified agent has accepted your lab appointment.',
        stageIndex: 4,
      );

    case 'sample_received_at_lab':
      return const _OrderStatusPresentation(
        title: 'Sample received at lab',
        description: 'The diagnostic lab has received your sample.',
        stageIndex: 5,
      );

    case 'sample_processing':
    case 'sample_testing':
    case 'testing':
    case 'sample_processed':
    case 'report_preparing':
    case 'report_in_making':
      return const _OrderStatusPresentation(
        title: 'Sample under testing',
        description: 'Your sample is currently being processed by the lab.',
        stageIndex: 6,
      );

    case 'report_ready':
      return const _OrderStatusPresentation(
        title: 'Your report is ready',
        description: 'Your diagnostic report is ready.',
        stageIndex: 7,
      );

    case 'report_out_for_delivery':
      return const _OrderStatusPresentation(
        title: 'Your report is on the way',
        description:
            'Your agent is travelling to your location with the report.',
        stageIndex: 8,
      );

    case 'report_delivered':
    case 'completed':
      return const _OrderStatusPresentation(
        title: 'Report delivered',
        description: 'Your diagnostic report has been delivered successfully.',
        stageIndex: 9,
      );

    default:
      return null;
  }
}

_OrderStatusPresentation? _directLabPresentationFor(String status) {
  switch (status) {
    case 'booking_requested':
    case 'uploaded':
    case 'processing':
      return const _OrderStatusPresentation(
        title: 'Choose your lab appointment',
        description:
            'Your selected tests are saved. Choose a slot to finish booking.',
        stageIndex: 0,
      );

    case 'booking_confirmed':
    case 'confirmed':
      return const _OrderStatusPresentation(
        title: 'Lab appointment scheduled',
        description:
            'Your tests and selected lab appointment slot are confirmed.',
        stageIndex: 0,
      );

    case 'assigned':
    case 'assigned_agent':
    case 'agent_assigned':
    case 'collection_agent_assigned':
      return const _OrderStatusPresentation(
        title: 'Agent assigned',
        description: 'A verified agent has accepted your lab appointment.',
        stageIndex: 1,
      );

    case 'sample_received_at_lab':
      return const _OrderStatusPresentation(
        title: 'Sample received at lab',
        description: 'The diagnostic lab has received your sample.',
        stageIndex: 2,
      );

    case 'sample_processing':
    case 'sample_testing':
    case 'testing':
    case 'sample_processed':
    case 'report_preparing':
    case 'report_in_making':
      return const _OrderStatusPresentation(
        title: 'Sample under testing',
        description: 'Your sample is currently being processed by the lab.',
        stageIndex: 3,
      );

    case 'report_ready':
      return const _OrderStatusPresentation(
        title: 'Your report is ready',
        description: 'Your diagnostic report is ready.',
        stageIndex: 4,
      );

    case 'report_out_for_delivery':
      return const _OrderStatusPresentation(
        title: 'Your report is on the way',
        description:
            'Your agent is travelling to your location with the report.',
        stageIndex: 5,
      );

    case 'report_delivered':
    case 'completed':
      return const _OrderStatusPresentation(
        title: 'Report delivered',
        description: 'Your diagnostic report has been delivered successfully.',
        stageIndex: 6,
      );

    default:
      return null;
  }
}

_OrderStatusPresentation _collectionPresentation(String status) {
  switch (status) {
    case 'agent_assigned':
    case 'assigned':
    case 'assigned_agent':
    case 'collection_agent_assigned':
      return const _OrderStatusPresentation(
        title: 'Collection executive assigned',
        description:
            'A collection executive has been assigned for your home collection.',
        stageIndex: 3,
      );

    case 'agent_out_for_collection':
    case 'out_for_collection':
    case 'executive_on_the_way':
      return const _OrderStatusPresentation(
        title: 'Executive is on the way',
        description:
            'Your collection executive is travelling to your selected address.',
        stageIndex: 4,
      );

    case 'sample_collected':
    case 'collected':
      return const _OrderStatusPresentation(
        title: 'Sample collected',
        description:
            'Your sample has been collected and is being sent to the lab.',
        stageIndex: 5,
      );

    default:
      return const _OrderStatusPresentation(
        title: 'Preparing sample collection',
        description:
            'Your booking is confirmed. Collection details will appear shortly.',
        stageIndex: 3,
      );
  }
}

_OrderStatusPresentation _labPresentation(String status) {
  switch (status) {
    case 'sample_out_for_testing':
    case 'sample_in_transit':
      return const _OrderStatusPresentation(
        title: 'Sample on the way to lab',
        description:
            'Your collected sample is being transported to the diagnostic lab.',
        stageIndex: 5,
      );

    case 'sample_received_at_lab':
      return const _OrderStatusPresentation(
        title: 'Sample received at lab',
        description:
            'Your sample has reached the lab and will be tested shortly.',
        stageIndex: 6,
      );

    case 'sample_processing':
    case 'sample_testing':
    case 'testing':
      return const _OrderStatusPresentation(
        title: 'Sample under testing',
        description: 'Your sample is currently being processed by the lab.',
        stageIndex: 7,
      );

    default:
      return const _OrderStatusPresentation(
        title: 'Report being prepared',
        description: 'Testing is complete and your report is being prepared.',
        stageIndex: 7,
      );
  }
}

Map<int, DateTime> _buildStageTimes(Order order) {
  final stageTimes = <int, DateTime>{0: order.createdAt};

  for (final entry in order.timeline) {
    final rawStatus = entry['status']?.toString() ?? '';
    final timestamp = _parseTimelineTime(entry['timestamp']);

    if (rawStatus.isEmpty ||
        timestamp == null ||
        _isRefundTimelineStatus(rawStatus)) {
      continue;
    }

    final stage = _presentationFor(
      rawStatus,
      directBooking: order.isDirectTestBooking,
      labVisit: order.isLabVisit,
    ).stageIndex;
    final existing = stageTimes[stage];

    if (existing == null || timestamp.isAfter(existing)) {
      stageTimes[stage] = timestamp;
    }
  }

  return stageTimes;
}

bool _isRefundTimelineStatus(String value) {
  final status = _normalizeStatus(value);
  return status == 'partially_refunded' || status == 'refunded';
}

DateTime? _parseTimelineTime(dynamic value) {
  return AppTime.parseUtc(value);
}

String _normalizeStatus(String value) {
  return value.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
}

String _formatCompactDateTime(DateTime value) {
  return AppTime.formatKolkataCompact(value);
}

String _formatDateTime(DateTime value) {
  return AppTime.formatKolkataFull(value);
}

BoxDecoration _quietSurfaceDecoration({double radius = 18}) {
  return BoxDecoration(
    color: _surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: _border),
  );
}

BoxDecoration _surfaceDecoration({double radius = 20}) {
  return BoxDecoration(
    color: _surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: _border),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF17213A).withValues(alpha: 0.035),
        blurRadius: 22,
        offset: const Offset(0, 8),
      ),
    ],
  );
}

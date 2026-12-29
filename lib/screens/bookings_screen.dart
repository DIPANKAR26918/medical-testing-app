import 'package:flutter/material.dart';
import '../widgets/testified_glyph.dart';

import '../models/index.dart';
import '../services/index.dart';
import '../utils/app_time.dart';
import '../utils/app_theme.dart';
import '../utils/test_pricing.dart';
import '../widgets/home/home_constants.dart';
import '../widgets/medical_test_catalog/medical_test_catalog_widgets.dart';

class BookingsScreen extends StatefulWidget {
  const BookingsScreen({
    required this.onBookNewTest,
    this.onUploadPrescription,
    this.previewOrders,
    super.key,
  });

  final VoidCallback onBookNewTest;
  final VoidCallback? onUploadPrescription;

  /// Optional static data for previews and deterministic layout tests.
  final List<Order>? previewOrders;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  AuthService? _authService;
  FirestoreService? _firestoreService;
  Stream<List<Order>>? _ordersStream;

  @override
  void initState() {
    super.initState();

    if (widget.previewOrders != null) return;

    final userId = (_authService ??= AuthService()).getUserId();
    if (userId == null || userId.isEmpty) return;

    _ordersStream = (_firestoreService ??= FirestoreService())
        .getUserOrders(userId);
  }

  @override
  Widget build(BuildContext context) {
    final previewOrders = widget.previewOrders;
    if (previewOrders != null) {
      return _buildBody(orders: previewOrders, isLoading: false);
    }

    final ordersStream = _ordersStream;
    if (ordersStream == null) {
      return _buildBody(orders: const <Order>[], isLoading: false);
    }

    return _buildOrdersStream(ordersStream);
  }

  Widget _buildOrdersStream(Stream<List<Order>> stream) {
    return StreamBuilder<List<Order>>(
      stream: stream,
      builder: (context, snapshot) {
        final orders = snapshot.data ?? const <Order>[];

        return _buildBody(
          orders: orders,
          isLoading:
              snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData,
          error: snapshot.error,
        );
      },
    );
  }

  Widget _buildBody({
    required List<Order> orders,
    required bool isLoading,
    Object? error,
  }) {
    final newestFirstOrders = List<Order>.of(orders)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return ColoredBox(
      color: _BookingPalette.background,
      child: ListView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          _BookingsHeader(onBookNewTest: widget.onBookNewTest),
          const SizedBox(height: 18),
          if (isLoading) ...[
            const _OrdersLoadingState(),
          ] else if (error != null) ...[
            _OrdersErrorState(
              onRetry: () {
                setState(() {});
              },
            ),
          ] else if (newestFirstOrders.isEmpty) ...[
            _EmptyBookingsState(
              onUploadPrescription: _openUploadPrescription,
              onBookTest: widget.onBookNewTest,
            ),
          ] else ...[
            _OrdersListSurface(
              orders: newestFirstOrders,
              isPastOrder: _isPastOrder,
              onOrderTap: _openOrderDetails,
            ),
          ],
        ],
      ),
    );
  }

  void _openUploadPrescription() {
    final callback = widget.onUploadPrescription;

    if (callback != null) {
      callback();
      return;
    }

    widget.onBookNewTest();
  }

  void _openOrderDetails(Order order) {
    Navigator.pushNamed(context, '/order-details', arguments: order);
  }

  bool _isPastOrder(Order order) {
    final status = order.status
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');

    return status == 'completed' ||
        status == 'done' ||
        status == 'report_delivered' ||
        status == 'cancelled' ||
        status == 'canceled';
  }
}

class _BookingsHeader extends StatelessWidget {
  const _BookingsHeader({required this.onBookNewTest});

  final VoidCallback onBookNewTest;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'My bookings',
                style: TextStyle(
                  color: _BookingPalette.ink,
                  fontSize: 26,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Track tests, reviews & past history',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _BookingPalette.muted,
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 42,
          height: 42,
          child: Tooltip(
            message: 'Book a new test',
            child: Semantics(
              button: true,
              label: 'Book a new test',
              child: Material(
                color: _BookingPalette.primarySoft,
                borderRadius: BorderRadius.circular(13),
                child: InkWell(
                  onTap: onBookNewTest,
                  borderRadius: BorderRadius.circular(13),
                  child: const Icon(
                    Icons.add_rounded,
                    color: _BookingPalette.primary,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _OrdersListSurface extends StatelessWidget {
  const _OrdersListSurface({
    required this.orders,
    required this.isPastOrder,
    required this.onOrderTap,
  });

  final List<Order> orders;
  final bool Function(Order) isPastOrder;
  final ValueChanged<Order> onOrderTap;

  bool _needsAction(Order order) {
    final status = _OrderRow._normalizeStatus(order.status);
    return (order.isPrescriptionBooking &&
            status == 'awaiting_user_approval') ||
        status == 'payment_pending';
  }

  @override
  Widget build(BuildContext context) {
    final actionOrders = <Order>[];
    final ongoingOrders = <Order>[];
    final pastOrders = <Order>[];

    for (final order in orders) {
      if (isPastOrder(order)) {
        pastOrders.add(order);
      } else if (_needsAction(order)) {
        actionOrders.add(order);
      } else {
        ongoingOrders.add(order);
      }
    }

    // Prioritize soonest scheduled appointment among ongoing bookings;
    // unscheduled ones follow newest-first order.
    ongoingOrders.sort((a, b) {
      final aSlot = a.collectionSlot?.startUtc;
      final bSlot = b.collectionSlot?.startUtc;
      if (aSlot != null && bSlot != null) return aSlot.compareTo(bSlot);
      if (aSlot != null) return -1;
      if (bSlot != null) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });

    final sections = <Widget>[];
    void addSection({
      required String title,
      required List<Order> items,
      bool accent = false,
    }) {
      if (items.isEmpty) return;
      if (sections.isNotEmpty) sections.add(const SizedBox(height: 22));
      sections.add(
        _SectionLabel(
          title: title,
          count: items.length,
          accent: accent,
        ),
      );
      sections.add(const SizedBox(height: 10));
      for (var index = 0; index < items.length; index++) {
        if (index > 0) sections.add(const SizedBox(height: 10));
        final order = items[index];
        sections.add(
          _OrderRow(
            order: order,
            isPast: isPastOrder(order),
            onTap: () => onOrderTap(order),
          ),
        );
      }
    }

    addSection(
      title: 'Needs attention',
      items: actionOrders,
      accent: true,
    );
    addSection(
      title: 'Ongoing',
      items: ongoingOrders,
    );
    addSection(
      title: 'Past',
      items: pastOrders,
    );

    return Column(
      key: const ValueKey('bookings-flat-list'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: sections,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.title,
    required this.count,
    this.accent = false,
  });

  final String title;
  final int count;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final color = accent ? _BookingPalette.warning : _BookingPalette.muted;
    final badgeBg = accent
        ? const Color(0xFFFFF1DA)
        : const Color(0xFFEDF1F6);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              color: accent ? _BookingPalette.warning : _BookingPalette.ink,
              fontSize: 13.5,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.1,
            ),
          ),
          const SizedBox(width: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: color,
                fontSize: 10.8,
                height: 1.1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({
    required this.order,
    required this.isPast,
    required this.onTap,
  });

  final Order order;
  final bool isPast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final needsApproval = _needsApproval(order);
    final isPaymentPending = _normalizeStatus(order.status) == 'payment_pending';
    final title = titleFor(order);
    final whenLabel = _whenLabel(order);
    final patientText = _patientLabel(order);
    final status = _OrderStatusPresentation.forOrder(order, isPast: isPast);
    final modeLabel = order.isLabVisit ? 'Lab visit' : 'Home collection';
    final subtitle = '$patientText · $modeLabel';
    final isCancelled = status.tone == _StatusTone.cancelled;
    final showPrice = order.price > 0 && !isCancelled;

    return Semantics(
      key: ValueKey<String>('booking-row-${order.orderId}'),
      button: true,
      label:
          '$title. ${status.label}. $whenLabel. Patient $patientText. $modeLabel.',
      hint: needsApproval
          ? 'Review and confirm the suggested tests'
          : 'View booking details',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: needsApproval || isPaymentPending
                    ? const Color(0xFFF3D49B)
                    : _BookingPalette.border,
              ),
              boxShadow: _BookingPalette.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Top: WHAT (test) + WHO & HOW (patient · mode) ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 13, 11, 11),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _BookingThumbnail(
                        order: order,
                        title: title,
                        muted: isCancelled,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isCancelled
                                    ? const Color(0xFF475569)
                                    : _BookingPalette.ink,
                                fontSize: 14.2,
                                height: 1.28,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _BookingPalette.muted,
                                fontSize: 12,
                                height: 1.3,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: _BookingPalette.softMuted,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                ),
                // ── Subtle divider separating identity from status/schedule ──
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: 13,
                  endIndent: 13,
                  color: Color(0xFFF1F5F9),
                ),
                // ── Footer: STATUS left | WHEN & PRICE / CTA right ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 9, 13, 10),
                  child: Row(
                    children: [
                      Flexible(
                        child: _StatusIndicator(status: status),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: needsApproval
                              ? const Text(
                                  'Review & confirm →',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _BookingPalette.warning,
                                    fontSize: 11.4,
                                    height: 1.15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )
                              : isPaymentPending && order.price > 0
                              ? Text(
                                  'Pay ${TestPricing.formatCurrency(order.price)} →',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _BookingPalette.warning,
                                    fontSize: 11.4,
                                    height: 1.15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )
                              : Text(
                                  showPrice
                                      ? '$whenLabel · ${TestPricing.formatCurrency(order.price)}'
                                      : whenLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isCancelled
                                        ? _BookingPalette.softMuted
                                        : _BookingPalette.muted,
                                    fontSize: 11.4,
                                    height: 1.15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _whenLabel(Order order) {
    final slot = order.collectionSlot;
    if (slot != null) {
      final date = AppTime.formatKolkata(slot.startUtc, pattern: 'dd MMM');
      final time = AppTime.formatKolkata(slot.startUtc, pattern: 'h:mm a');
      return '$date, $time';
    }
    return _formatDate(order.createdAt);
  }

  static String titleFor(Order order) {
    if (_needsApproval(order)) {
      return 'Your test list is ready';
    }

    final hasPrescription = order.prescriptionImagePath.trim().isNotEmpty;

    final tests = order.testList
        .map((test) => test.trim())
        .where((test) => test.isNotEmpty)
        .toList();

    if (hasPrescription && tests.isEmpty) {
      return 'Prescription review';
    }

    if (tests.length == 1) {
      return tests.first;
    }

    if (tests.length > 1) {
      return '${tests.first} +${tests.length - 1} more';
    }

    if (hasPrescription) {
      return 'Prescription uploaded';
    }

    return 'Lab test booking';
  }

  static String _patientLabel(Order order) {
    final patientName = order.patientName?.trim();

    if (patientName != null && patientName.isNotEmpty) {
      return patientName;
    }

    return 'You';
  }

  static String _formatDate(DateTime value) {
    return AppTime.formatKolkata(value, pattern: 'dd MMM');
  }

  static bool _needsApproval(Order order) {
    return order.isPrescriptionBooking &&
        _normalizeStatus(order.status) == 'awaiting_user_approval';
  }

  static String _normalizeStatus(String value) {
    return value.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
  }
}

class _StatusIndicator extends StatelessWidget {
  const _StatusIndicator({required this.status});

  final _OrderStatusPresentation status;

  @override
  Widget build(BuildContext context) {
    final (foreground, background) = switch (status.tone) {
      _StatusTone.active => (_BookingPalette.primary, _BookingPalette.primarySoft),
      _StatusTone.attention => (_BookingPalette.warning, const Color(0xFFFFF7E8)),
      _StatusTone.completed => (_BookingPalette.success, const Color(0xFFEAF7EF)),
      _StatusTone.cancelled => (_BookingPalette.muted, const Color(0xFFF1F5F9)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(
              color: foreground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              status.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 10.8,
                height: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingThumbnail extends StatelessWidget {
  const _BookingThumbnail({
    required this.order,
    required this.title,
    this.muted = false,
  });

  final Order order;
  final String title;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final prescription = order.isPrescriptionBooking;
    final glyph = prescription
        ? TestifiedGlyphType.prescription
        : testifiedGlyphForCategory(
            order.testList.isNotEmpty ? order.testList.first : title,
          );
    final background = muted
        ? const Color(0xFFF1F5F9)
        : prescription
        ? HomeColors.accentSoft
        : _BookingPalette.primarySoft;
    final borderColor = muted
        ? const Color(0xFFE2E8F0)
        : prescription
        ? const Color(0xFFF0DDE1)
        : const Color(0xFFDCE7F9);

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: borderColor),
      ),
      alignment: Alignment.center,
      child: TestifiedGlyph(
        type: glyph,
        size: 23,
        muted: muted,
      ),
    );
  }
}

enum _StatusTone { active, attention, completed, cancelled }

class _OrderStatusPresentation {
  const _OrderStatusPresentation({required this.label, required this.tone});

  final String label;
  final _StatusTone tone;

  factory _OrderStatusPresentation.forOrder(
    Order order, {
    required bool isPast,
  }) {
    final status = order.status
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');

    if (order.isPrescriptionBooking && status == 'awaiting_user_approval') {
      return const _OrderStatusPresentation(
        label: 'Action needed',
        tone: _StatusTone.attention,
      );
    }

    if (status == 'payment_pending') {
      return _OrderStatusPresentation(
        label: order.paymentStatus == 'failed'
            ? 'Payment failed'
            : 'Payment pending',
        tone: order.paymentStatus == 'failed'
            ? _StatusTone.cancelled
            : _StatusTone.attention,
      );
    }

    if (status == 'cancelled' || status == 'canceled') {
      return const _OrderStatusPresentation(
        label: 'Cancelled',
        tone: _StatusTone.cancelled,
      );
    }

    if (isPast ||
        status == 'completed' ||
        status == 'done' ||
        status == 'report_delivered') {
      return const _OrderStatusPresentation(
        label: 'Completed',
        tone: _StatusTone.completed,
      );
    }

    return switch (status) {
      'uploaded' || 'processing' => const _OrderStatusPresentation(
        label: 'In progress',
        tone: _StatusTone.attention,
      ),
      'confirmed' => const _OrderStatusPresentation(
        label: 'Confirmed',
        tone: _StatusTone.active,
      ),
      'booking_requested' => const _OrderStatusPresentation(
        label: 'Confirming',
        tone: _StatusTone.attention,
      ),
      'booking_confirmed' => const _OrderStatusPresentation(
        label: 'Confirmed',
        tone: _StatusTone.active,
      ),
      'assigned' => const _OrderStatusPresentation(
        label: 'Agent assigned',
        tone: _StatusTone.active,
      ),
      'agent_out_for_collection' => const _OrderStatusPresentation(
        label: 'On the way',
        tone: _StatusTone.active,
      ),
      'collected' || 'sample_collected' => const _OrderStatusPresentation(
        label: 'Sample collected',
        tone: _StatusTone.active,
      ),
      'sample_out_for_testing' || 'sample_received_at_lab' =>
        const _OrderStatusPresentation(
          label: 'At the lab',
          tone: _StatusTone.active,
        ),
      'testing' || 'sample_processing' => const _OrderStatusPresentation(
        label: 'Lab processing',
        tone: _StatusTone.active,
      ),
      'sample_processed' || 'report_ready' => const _OrderStatusPresentation(
        label: 'Report ready',
        tone: _StatusTone.completed,
      ),
      'report_out_for_delivery' => const _OrderStatusPresentation(
        label: 'Report on the way',
        tone: _StatusTone.active,
      ),
      _ => const _OrderStatusPresentation(
        label: 'In progress',
        tone: _StatusTone.attention,
      ),
    };
  }
}

class _EmptyBookingsState extends StatelessWidget {
  const _EmptyBookingsState({
    required this.onUploadPrescription,
    required this.onBookTest,
  });

  final VoidCallback onUploadPrescription;
  final VoidCallback onBookTest;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 38, 12, 0),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: _BookingPalette.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const TestifiedGlyph(
              type: TestifiedGlyphType.calendar,
              size: 36,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'No bookings yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _BookingPalette.ink,
              fontSize: 19,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.25,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Upload a prescription or book a lab test to get started.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _BookingPalette.muted,
              fontSize: 13,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 26),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: onUploadPrescription,
              style: ElevatedButton.styleFrom(
                backgroundColor: _BookingPalette.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  fontFamily: AppTheme.fontFamily,
                ),
              ),
              child: const Text('Upload prescription'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              onPressed: onBookTest,
              style: OutlinedButton.styleFrom(
                foregroundColor: _BookingPalette.primary,
                side: const BorderSide(color: _BookingPalette.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  fontFamily: AppTheme.fontFamily,
                ),
              ),
              child: const Text('Book test'),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrdersLoadingState extends StatefulWidget {
  const _OrdersLoadingState();

  @override
  State<_OrdersLoadingState> createState() => _OrdersLoadingStateState();
}

class _OrdersLoadingStateState extends State<_OrdersLoadingState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _shimmerBar({
    double? width,
    required double height,
    double radius = 6,
  }) {
    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE7ECF3),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    return AnimatedBuilder(
      animation: _controller,
      child: box,
      builder: (context, child) {
        final shift = -1.2 + (_controller.value * 2.4);
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(shift - 0.85, 0),
              end: Alignment(shift + 0.85, 0),
              colors: const [
                Color(0xFFE7ECF3),
                Color(0xFFF6F8FC),
                Color(0xFFE7ECF3),
              ],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _shimmerBar(width: 96, height: 14, radius: 5),
        const SizedBox(height: 10),
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _BookingPalette.border),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 13, 11, 11),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _shimmerBar(width: 44, height: 44, radius: 13),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: i.isEven ? 0.78 : 0.62,
                              child: _shimmerBar(height: 14, radius: 5),
                            ),
                            const SizedBox(height: 7),
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: 0.54,
                              child: _shimmerBar(height: 11, radius: 4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: 13,
                  endIndent: 13,
                  color: Color(0xFFF1F5F9),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
                  child: Row(
                    children: [
                      _shimmerBar(width: 78, height: 19, radius: 99),
                      const Spacer(),
                      _shimmerBar(width: 92, height: 11, radius: 4),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _OrdersErrorState extends StatelessWidget {
  const _OrdersErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _BookingPalette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: _BookingPalette.primarySoft,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const TestifiedGlyph(
              type: TestifiedGlyphType.cloudOff,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Bookings could not load right now.',
              style: TextStyle(
                color: _BookingPalette.ink,
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _BookingPalette {
  const _BookingPalette._();

  static const Color background = Color(0xFFFAFBFC);
  static const Color ink = Color(0xFF0F172A);
  static const Color muted = Color(0xFF64748B);
  static const Color softMuted = Color(0xFF94A3B8);
  static const Color border = Color(0xFFE6EAF0);

  static const Color primary = Color(0xFF2563EB);
  static const Color primarySoft = Color(0xFFEEF3FA);
  static const Color success = Color(0xFF15803D);
  static const Color warning = Color(0xFFB45309);

  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: .022),
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ];
}

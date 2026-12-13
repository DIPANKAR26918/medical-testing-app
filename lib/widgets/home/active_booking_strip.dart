import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/order.dart';
import 'home_constants.dart';

class ActiveBookingStrip extends StatelessWidget {
  const ActiveBookingStrip({
    required this.orders,
    required this.onOrderTap,
    super.key,
  });

  final List<Order> orders;
  final ValueChanged<Order> onOrderTap;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Your Active Orders',
                  style: HomeTextStyles.sectionTitle,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: HomeColors.primarySoft,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '${orders.length} ${orders.length == 1 ? 'active' : 'active'}',
                  style: const TextStyle(
                    color: HomeColors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 126,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 3),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: orders.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final order = orders[index];
              return _ActiveBookingCard(
                order: order,
                onTap: () => onOrderTap(order),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ActiveBookingCard extends StatelessWidget {
  const _ActiveBookingCard({
    required this.order,
    required this.onTap,
  });

  final Order order;
  final VoidCallback onTap;

  String get _normalizedStatus => order.status
      .trim()
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(' ', '_');

  String _statusLabel() {
    switch (_normalizedStatus) {
      case 'uploaded':
        return 'Under Review';
      case 'confirmed':
        return 'Confirmed';
      case 'assigned':
        return 'Agent Assigned';
      case 'collected':
        return 'Sample Collected';
      case 'testing':
        return 'Processing';
      case 'completed':
        return 'Report Ready';
      case 'payment_pending':
        return 'Payment Pending';
      default:
        final words = _normalizedStatus
            .split('_')
            .where((word) => word.isNotEmpty)
            .map((word) => word[0].toUpperCase() + word.substring(1));
        return words.join(' ');
    }
  }

  Color _statusColor() {
    switch (_normalizedStatus) {
      case 'confirmed':
      case 'assigned':
      case 'completed':
        return HomeColors.statusGreen;
      case 'collected':
      case 'testing':
      case 'payment_pending':
        return HomeColors.statusAmber;
      case 'uploaded':
        return HomeColors.statusBlue;
      default:
        return HomeColors.textMuted;
    }
  }

  String _testName() {
    if (order.testList.isEmpty) return 'Prescription Order';
    if (order.testList.length == 1) return order.testList.first;
    return '${order.testList.first} + ${order.testList.length - 1} more';
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = _statusLabel();
    final statusColor = _statusColor();
    final testName = _testName();
    final dateLabel = DateFormat('MMM d, yyyy').format(order.createdAt);

    return Semantics(
      button: true,
      label: 'Track order. $testName. Status: $statusLabel. Booked on $dateLabel.',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Ink(
            width: 292,
            height: 118,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: HomeColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x080D2445),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(15, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: .09),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              statusLabel,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          color: HomeColors.primarySoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: HomeColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    testName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: HomeColors.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.1,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Booked on $dateLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: HomeColors.textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

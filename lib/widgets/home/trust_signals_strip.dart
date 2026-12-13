import 'package:flutter/material.dart';

import 'home_constants.dart';

class TrustSignalsStrip extends StatelessWidget {
  const TrustSignalsStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: _buildMetric(
              Icons.science_outlined,
              '10,000+',
              'Samples collected',
            ),
          ),
          _buildDivider(),
          Expanded(
            child: _buildMetric(
              Icons.verified_outlined,
              'NABL',
              'Accredited labs',
            ),
          ),
          _buildDivider(),
          Expanded(
            child: _buildMetric(
              Icons.schedule_outlined,
              '24–48 hrs',
              'Report delivery',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetric(IconData icon, String value, String label) {
    return Semantics(
      label: '$value $label',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: HomeColors.primary),
          const SizedBox(height: 7),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: HomeColors.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              height: 1.2,
              fontWeight: FontWeight.w400,
              color: HomeColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Container(
      width: 1,
      height: 34,
      color: HomeColors.border,
      margin: const EdgeInsets.symmetric(horizontal: 7),
    );
  }
}

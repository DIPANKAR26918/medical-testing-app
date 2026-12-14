import 'package:flutter/material.dart';

import 'home_constants.dart';

class TrustSignalsStrip extends StatelessWidget {
  const TrustSignalsStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          Expanded(
            child: _ServiceHighlight(
              icon: Icons.home_outlined,
              accentColor: HomeColors.primary,
              label: 'Home sample collection',
            ),
          ),
          _divider(),
          const Expanded(
            child: _ServiceHighlight(
              icon: Icons.apartment_outlined,
              accentColor: HomeColors.secondary,
              label: 'Lab visit options',
            ),
          ),
          _divider(),
          const Expanded(
            child: _ServiceHighlight(
              icon: Icons.description_outlined,
              accentColor: HomeColors.accent,
              label: 'Digital reports',
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() {
    return Container(
      width: 1,
      height: 28,
      color: HomeColors.border,
      margin: const EdgeInsets.symmetric(horizontal: 7),
    );
  }
}

class _ServiceHighlight extends StatelessWidget {
  const _ServiceHighlight({
    required this.icon,
    required this.accentColor,
    required this.label,
  });

  final IconData icon;
  final Color accentColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: accentColor),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: HomeColors.textSecondary,
              fontSize: 9.5,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

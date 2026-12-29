import 'package:flutter/material.dart';

import '../testified_glyph.dart';
import 'home_constants.dart';

class TrustSignalsStrip extends StatelessWidget {
  const TrustSignalsStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          const Expanded(
            child: _ServiceHighlight(
              icon: TestifiedGlyphType.collection,
              label: 'Home sample collection',
            ),
          ),
          _divider(),
          const Expanded(
            child: _ServiceHighlight(
              icon: TestifiedGlyphType.lab,
              label: 'Lab visit options',
            ),
          ),
          _divider(),
          const Expanded(
            child: _ServiceHighlight(
              icon: TestifiedGlyphType.cases,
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
    required this.label,
  });

  final TestifiedGlyphType icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TestifiedGlyph(type: icon, size: 23),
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

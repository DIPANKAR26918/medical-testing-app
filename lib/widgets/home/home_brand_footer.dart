import 'package:flutter/material.dart';

import 'home_constants.dart';

class HomeBrandFooter extends StatelessWidget {
  const HomeBrandFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      key: const ValueKey('home-brand-footer'),
      padding: EdgeInsets.fromLTRB(20, 28, 20, bottomInset + 104),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 1,
            width: double.infinity,
            color: HomeColors.borderLight,
          ),
          const SizedBox(height: 25),
          Image.asset(
            'assets/images/testified_wordmark.webp',
            key: const ValueKey('home-brand-wordmark'),
            width: 142,
            height: 38,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            semanticLabel: 'Testified',
          ),
          const SizedBox(height: 11),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TricolourMark(),
              SizedBox(width: 8),
              Text(
                'Made in India, with love',
                style: TextStyle(
                  color: HomeColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.15,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TricolourMark extends StatelessWidget {
  const _TricolourMark();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(1.5),
      child: SizedBox(
        width: 14,
        height: 9,
        child: Column(
          children: [
            const Expanded(
              child: ColoredBox(color: Color(0xFFFF9933)),
            ),
            const Expanded(
              child: ColoredBox(color: Color(0xFFDDE4EE)),
            ),
            const Expanded(
              child: ColoredBox(color: Color(0xFF138808)),
            ),
          ],
        ),
      ),
    );
  }
}

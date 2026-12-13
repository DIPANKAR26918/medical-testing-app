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
            excludeFromSemantics: true,
          ),
          const SizedBox(height: 11),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TricolourMark(),
              SizedBox(width: 8),
              Text(
                'MADE IN INDIA',
                style: TextStyle(
                  color: HomeColors.textSecondary,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.05,
                ),
              ),
              SizedBox(width: 7),
              Icon(
                Icons.favorite_rounded,
                size: 10,
                color: Color(0xFFB66B78),
              ),
              SizedBox(width: 7),
              Text(
                'WITH LOVE',
                style: TextStyle(
                  color: HomeColors.textSecondary,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.05,
                ),
              ),
              SizedBox(width: 8),
              _TricolourMark(),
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
    return SizedBox(
      width: 13,
      height: 3,
      child: Row(
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFFFF9933),
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(2),
                ),
              ),
            ),
          ),
          const Expanded(
            child: ColoredBox(color: Color(0xFFDDE4EE)),
          ),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFF138808),
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

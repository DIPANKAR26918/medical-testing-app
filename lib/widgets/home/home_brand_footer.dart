import 'package:flutter/material.dart';

import 'home_constants.dart';

class HomeBrandFooter extends StatelessWidget {
  const HomeBrandFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      key: const ValueKey('home-brand-footer'),
      padding: EdgeInsets.fromLTRB(24, 64, 20, bottomInset + 104),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Made in India,\nwith love.',
          key: const ValueKey('home-brand-signoff-text'),
          textAlign: TextAlign.left,
          style: const TextStyle(
            fontFamily: 'Lato',
            fontSize: 44,
            height: 0.96,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.5,
            color: Color(0xFFAEB7BF),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../location_card.dart';
import 'home_constants.dart';
import 'search_command_bar.dart';

/// The first fold of the home screen: location, a human greeting and the
/// fastest route into the diagnostic catalogue.
class AmbientHeader extends StatelessWidget {
  const AmbientHeader({
    required this.firstName,
    required this.hour,
    this.locationWidget,
    this.onSearch,
    super.key,
  });

  final String firstName;
  final int hour;
  final Widget? locationWidget;
  final VoidCallback? onSearch;

  String get _salutation {
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String get _greeting {
    final trimmedName = firstName.trim();
    return trimmedName.isEmpty ? _salutation : '$_salutation, $trimmedName';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF153F98), Color(0xFF286FE0)],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x241D4ED8),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: 'Delivery location',
              button: true,
              child: locationWidget ?? const LocationCard(),
            ),
            const SizedBox(height: 21),
            Semantics(
              header: true,
              label: 'Greeting: $_greeting',
              child: Text(
                _greeting,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  height: 1.12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.45,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Book a test. Get your sample collected at home.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .84),
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: 17),
            SearchCommandBar(onTap: onSearch),
          ],
        ),
      ),
    );
  }
}

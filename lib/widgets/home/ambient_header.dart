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
          colors: [Color(0xFFE7F0FF), Color(0xFFF1F6FF)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0xFFDCE7F8)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D1D4ED8),
            blurRadius: 20,
            offset: Offset(0, 8),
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
            const SizedBox(height: 20),
            Semantics(
              header: true,
              label: 'Greeting: $_greeting',
              child: Text(
                _greeting,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: HomeColors.navy,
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
              style: const TextStyle(
                color: HomeColors.textSecondary,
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

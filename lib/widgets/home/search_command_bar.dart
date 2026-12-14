import 'package:flutter/material.dart';

import '../../screens/search_screen.dart';
import 'home_constants.dart';

/// A static search entry point: hint text stays quiet while the home feed
/// scrolls, instead of scheduling a timer and recurring transition animations.
class SearchCommandBar extends StatelessWidget {
  const SearchCommandBar({super.key, this.onTap});

  final VoidCallback? onTap;

  void _handleTap(BuildContext context) {
    final callback = onTap;
    if (callback != null) {
      callback();
      return;
    }

    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const SearchScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final offset = Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeInOut)).animate(animation);

          return SlideTransition(position: offset, child: child);
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Search for medical tests',
      hint: 'Double tap to open search screen',
      button: true,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: const ValueKey('home-search-command-bar'),
          onTap: () => _handleTap(context),
          borderRadius: BorderRadius.circular(16),
          splashColor: HomeColors.secondary.withValues(alpha: 0.08),
          highlightColor: HomeColors.secondary.withValues(alpha: 0.04),
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFDDE6F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  spreadRadius: -2,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: const Row(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 22,
                  color: HomeColors.secondary,
                ),
                SizedBox(width: 11),
                Expanded(
                  child: Text(
                    'Search tests, e.g. CBC, Thyroid, Vitamin D',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: HomeColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

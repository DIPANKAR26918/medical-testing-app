import 'dart:async';

import 'package:flutter/material.dart';

import '../../screens/search_screen.dart';
import '../testified_glyph.dart';
import 'home_constants.dart';

/// The search hint rotates inside its own small subtree. Updating the hint
/// does not rebuild the rest of the home header or its decorated surface.
class SearchCommandBar extends StatefulWidget {
  const SearchCommandBar({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  State<SearchCommandBar> createState() => _SearchCommandBarState();
}

class _SearchCommandBarState extends State<SearchCommandBar> {
  static const List<String> _hints = [
    'Search for CBC, Thyroid, Vitamin D...',
    'Search blood tests',
    'Search diabetes screening',
    'Search full body checkup',
    'Search liver function tests',
    'Search kidney profile',
  ];

  final ValueNotifier<int> _currentIndex = ValueNotifier<int>(0);
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    _hintTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      _currentIndex.value = (_currentIndex.value + 1) % _hints.length;
    });
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _currentIndex.dispose();
    super.dispose();
  }

  void _handleTap(BuildContext context) {
    final callback = widget.onTap;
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
            child: Row(
              children: [
                const TestifiedGlyph(
                  type: TestifiedGlyphType.search,
                  size: 21,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: RepaintBoundary(
                    child: ValueListenableBuilder<int>(
                      valueListenable: _currentIndex,
                      builder: (context, currentIndex, child) {
                        return ClipRRect(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 700),
                            transitionBuilder:
                                (Widget child, Animation<double> animation) {
                                  final offsetAnimation = Tween<Offset>(
                                    begin:
                                        child.key == ValueKey<int>(currentIndex)
                                            ? const Offset(0, 0.5)
                                            : const Offset(0, -0.5),
                                    end: Offset.zero,
                                  ).animate(animation);

                                  return FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: offsetAnimation,
                                      child: child,
                                    ),
                                  );
                                },
                            child: Align(
                              key: ValueKey<int>(currentIndex),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _hints[currentIndex],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                  color: HomeColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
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

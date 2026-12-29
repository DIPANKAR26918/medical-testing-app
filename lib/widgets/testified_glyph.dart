import 'package:flutter/material.dart';

/// Shared purpose-drawn icons used across the Testified apps.
enum TestifiedGlyphType {
  calendar,
  cases,
  clock,
  collection,
  email,
  home,
  lab,
  location,
  notifications,
  phone,
  prescription,
  profile,
  qualification,
  route,
  settings,
  shield,
  support,
  work,
}

class TestifiedGlyph extends StatelessWidget {
  const TestifiedGlyph({
    required this.type,
    this.size = 24,
    this.muted = false,
    this.semanticLabel,
    super.key,
  });

  final TestifiedGlyphType type;
  final double size;
  final bool muted;
  final String? semanticLabel;

  static const ColorFilter _mutedFilter = ColorFilter.matrix([
    0.299, 0.587, 0.114, 0, 0,
    0.299, 0.587, 0.114, 0, 0,
    0.299, 0.587, 0.114, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    Widget glyph = Image.asset(
      'assets/icons/${type.name}.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => Icon(
        Icons.image_not_supported_outlined,
        size: size,
        color: const Color(0xFF8B96A7),
      ),
    );

    if (muted) {
      glyph = ColorFiltered(colorFilter: _mutedFilter, child: glyph);
    }

    return Semantics(
      image: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox.square(dimension: size, child: glyph),
      ),
    );
  }
}

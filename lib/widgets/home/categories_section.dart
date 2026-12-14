import 'package:flutter/material.dart';

import '../../data/categories_data.dart';
import 'home_constants.dart';

class CategoriesSection extends StatelessWidget {
  const CategoriesSection({
    super.key,
    this.onViewAll,
    this.onCategoryTap,
  });

  final VoidCallback? onViewAll;
  final ValueChanged<String>? onCategoryTap;

  String? _categoryImagePath(String name) {
    final lower = name.toLowerCase();

    if (lower.contains('blood')) {
      return 'assets/images/medical_categories/blood.webp';
    }
    if (lower.contains('heart')) {
      return 'assets/images/medical_categories/heart.webp';
    }
    if (lower.contains('immunity')) {
      return 'assets/images/medical_categories/immunity.webp';
    }
    if (lower.contains('kidney')) {
      return 'assets/images/medical_categories/kidney.webp';
    }
    if (lower.contains('liver')) {
      return 'assets/images/medical_categories/liver.webp';
    }
    if (lower.contains('thyroid')) {
      return 'assets/images/medical_categories/thyroid.webp';
    }
    if (lower.contains('vitamin')) {
      return 'assets/images/medical_categories/vitamins.webp';
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Text(
                  'Health concerns',
                  style: HomeTextStyles.sectionTitle,
                ),
              ),
              const SizedBox(width: 10),
              _ViewAllConcernsButton(onTap: onViewAll),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 145,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(right: 20),
            itemCount: categories.length,
            separatorBuilder: (context, index) => const SizedBox(width: 11),
            itemBuilder: (context, index) {
              final category = categories[index];
              final name = category['name'] as String;
              final backgroundColor =
                  category['color'] as Color? ?? HomeColors.primarySoft;
              final icon = category['icon'] as IconData?;
              final iconColor =
                  category['iconColor'] as Color? ?? HomeColors.primary;

              return _HealthConcernCard(
                key: ValueKey('health-concern-card-$name'),
                name: name,
                imagePath: _categoryImagePath(name),
                icon: icon,
                iconColor: iconColor,
                backgroundColor: backgroundColor,
                onTap: onCategoryTap == null
                    ? null
                    : () => onCategoryTap!(name),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ViewAllConcernsButton extends StatelessWidget {
  const _ViewAllConcernsButton({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'View all health concerns',
      child: Material(
        color: HomeColors.primarySoft,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(99),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'View all',
                  style: TextStyle(
                    color: HomeColors.primaryDark,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(width: 4),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: HomeColors.primaryDark,
                  size: 13,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HealthConcernCard extends StatelessWidget {
  const _HealthConcernCard({
    required this.name,
    required this.imagePath,
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
    required this.onTap,
    super.key,
  });

  final String name;
  final String? imagePath;
  final IconData? icon;
  final Color iconColor;
  final Color backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final topColor = Color.lerp(backgroundColor, iconColor, .08)!;
    final lowerColor = Color.lerp(backgroundColor, Colors.white, .12)!;
    final borderColor = Color.lerp(iconColor, backgroundColor, .68)!;

    return Semantics(
      button: onTap != null,
      label: name,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          width: 151,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [topColor, lowerColor],
            ),
            borderRadius: radius,
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: iconColor.withValues(alpha: .13),
                blurRadius: 13,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: SizedBox(
              height: 145,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      // This artwork is static. Mark it as cacheable so the
                      // curved colour field is not needlessly rasterized again
                      // as the horizontal and vertical lists move.
                      isComplex: true,
                      willChange: false,
                      painter: _ConcernColourArtworkPainter(iconColor),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 3,
                    child: _ConcernArtwork(
                      imagePath: imagePath,
                      icon: icon,
                      iconColor: iconColor,
                      backgroundColor: backgroundColor,
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 10,
                    bottom: 13,
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: HomeColors.navy,
                        fontSize: 13.5,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A broad, translucent colour field gives each card a visible colour identity.
/// Its curved lower edge keeps the illustration area expressive without
/// introducing another nested card or decorative badge.
class _ConcernColourArtworkPainter extends CustomPainter {
  const _ConcernColourArtworkPainter(this.accentColor);

  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final fieldPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          accentColor.withValues(alpha: .30),
          accentColor.withValues(alpha: .10),
        ],
      ).createShader(bounds);

    final colourField = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * .48)
      ..cubicTo(
        size.width * .78,
        size.height * .39,
        size.width * .70,
        size.height * .70,
        size.width * .43,
        size.height * .63,
      )
      ..cubicTo(
        size.width * .22,
        size.height * .57,
        size.width * .16,
        size.height * .72,
        0,
        size.height * .61,
      )
      ..close();
    canvas.drawPath(colourField, fieldPaint);

    final strokePaint = Paint()
      ..color = accentColor.withValues(alpha: .38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final sweep = Path()
      ..moveTo(size.width * .38, size.height * .18)
      ..cubicTo(
        size.width * .54,
        size.height * .04,
        size.width * .76,
        size.height * .10,
        size.width * .92,
        size.height * .31,
      );
    canvas.drawPath(sweep, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _ConcernColourArtworkPainter oldDelegate) {
    return oldDelegate.accentColor != accentColor;
  }
}

class _ConcernArtwork extends StatelessWidget {
  const _ConcernArtwork({
    required this.imagePath,
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
  });

  final String? imagePath;
  final IconData? icon;
  final Color iconColor;
  final Color backgroundColor;

  ColorFilter _duotoneFilter() {
    final light = Color.lerp(iconColor, backgroundColor, .42)!;

    return ColorFilter.matrix([
      (light.red - iconColor.red) / 255,
      0,
      0,
      0,
      iconColor.red.toDouble(),
      0,
      (light.green - iconColor.green) / 255,
      0,
      0,
      iconColor.green.toDouble(),
      0,
      0,
      (light.blue - iconColor.blue) / 255,
      0,
      iconColor.blue.toDouble(),
      0,
      0,
      0,
      1,
      0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (imagePath == null) {
      return SizedBox(
        width: 98,
        height: 98,
        child: Center(
          child: Icon(
            icon ?? Icons.medical_services_outlined,
            color: iconColor,
            size: 60,
          ),
        ),
      );
    }

    return ColorFiltered(
      colorFilter: _duotoneFilter(),
      child: Image.asset(
        imagePath!,
        width: 98,
        height: 98,
        fit: BoxFit.contain,
        cacheWidth: 196,
        filterQuality: FilterQuality.low,
        errorBuilder: (context, error, stackTrace) {
          return Icon(
            icon ?? Icons.medical_services_outlined,
            color: iconColor,
            size: 60,
          );
        },
      ),
    );
  }
}

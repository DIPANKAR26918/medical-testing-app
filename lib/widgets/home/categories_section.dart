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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EXPLORE BY HEALTH NEED',
                      style: TextStyle(
                        color: HomeColors.primary,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Browse by Health Concern',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: HomeTextStyles.sectionTitle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _ViewAllConcernsButton(onTap: onViewAll),
            ],
          ),
        ),
        const SizedBox(height: 5),
        const Padding(
          padding: EdgeInsets.only(right: 20),
          child: Text(
            'Find tests grouped around what matters to you.',
            style: TextStyle(
              color: HomeColors.textSecondary,
              fontSize: 12,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 14),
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
                  'All concerns',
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
    final cardColor = Color.lerp(backgroundColor, Colors.white, .18)!;
    final borderColor = Color.lerp(backgroundColor, HomeColors.border, .62)!;

    return Semantics(
      button: onTap != null,
      label: '$name. Explore related tests.',
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          width: 151,
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: radius,
            border: Border.all(color: borderColor),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: SizedBox(
              height: 145,
              child: Stack(
                children: [
                  Positioned(
                    top: 5,
                    right: 7,
                    child: _ConcernArtwork(
                      imagePath: imagePath,
                      icon: icon,
                      iconColor: iconColor,
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 10,
                    bottom: 11,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: HomeColors.navy,
                            fontSize: 13,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.15,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Explore',
                              style: TextStyle(
                                color: HomeColors.primaryDark,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.arrow_outward_rounded,
                              color: HomeColors.primaryDark,
                              size: 12,
                            ),
                          ],
                        ),
                      ],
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

class _ConcernArtwork extends StatelessWidget {
  const _ConcernArtwork({
    required this.imagePath,
    required this.icon,
    required this.iconColor,
  });

  final String? imagePath;
  final IconData? icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    if (imagePath == null) {
      return Icon(
        icon ?? Icons.medical_services_outlined,
        color: iconColor,
        size: 48,
      );
    }

    return Image.asset(
      imagePath!,
      width: 82,
      height: 82,
      fit: BoxFit.contain,
      cacheWidth: 164,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) {
        return Icon(
          icon ?? Icons.medical_services_outlined,
          color: iconColor,
          size: 48,
        );
      },
    );
  }
}

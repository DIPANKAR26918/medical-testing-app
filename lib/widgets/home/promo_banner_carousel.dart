import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import 'home_constants.dart';

class _BannerData {
  const _BannerData({
    required this.imagePath,
    required this.label,
  });

  final String imagePath;
  final String label;
}

class PromoBannerCarousel extends StatefulWidget {
  const PromoBannerCarousel({
    this.onBannerTap,
    super.key,
  });

  final ValueChanged<int>? onBannerTap;

  @override
  State<PromoBannerCarousel> createState() => _PromoBannerCarouselState();
}

class _PromoBannerCarouselState extends State<PromoBannerCarousel> {
  int _currentIndex = 0;

  // These image files are already registered in pubspec.yaml. The previous
  // references pointed at unregistered assets, so Image.asset always showed
  // the fallback placeholder instead of the actual promotional artwork.
  static const _banners = [
    _BannerData(
      imagePath: 'assets/images/premium_full_body_checkup.png',
      label: 'Full Body Checkup',
    ),
    _BannerData(
      imagePath: 'assets/images/diabetes_screening_banner.jpeg',
      label: 'Diabetes Screening',
    ),
    _BannerData(
      imagePath: 'assets/images/premium_quick_reports.png',
      label: 'Quick Reports',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Promotional banner carousel',
          child: CarouselSlider.builder(
            itemCount: _banners.length,
            options: CarouselOptions(
              height: 180,
              viewportFraction: 1.0,
              autoPlay: true,
              autoPlayInterval: const Duration(seconds: 4),
              autoPlayCurve: Curves.easeInOut,
              enableInfiniteScroll: true,
              onPageChanged: (index, reason) {
                setState(() => _currentIndex = index);
              },
              scrollPhysics: const BouncingScrollPhysics(),
            ),
            itemBuilder: (context, index, realIndex) {
              final banner = _banners[index];
              final radius = BorderRadius.circular(18);

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Semantics(
                  label: 'Promotional banner: ${banner.label}',
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onBannerTap == null
                        ? null
                        : () => widget.onBannerTap!(index),
                    child: ClipRRect(
                      borderRadius: radius,
                      child: Image.asset(
                        banner.imagePath,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: 180,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            height: 180,
                            width: double.infinity,
                            color: HomeColors.primarySoft,
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.image_not_supported_outlined,
                                  size: 30,
                                  color: HomeColors.textMuted,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  banner.label,
                                  style: const TextStyle(
                                    color: HomeColors.textSecondary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          label: 'Carousel indicator, page ${_currentIndex + 1} of ${_banners.length}',
          child: AnimatedSmoothIndicator(
            activeIndex: _currentIndex,
            count: _banners.length,
            effect: const ExpandingDotsEffect(
              activeDotColor: HomeColors.primary,
              dotColor: HomeColors.border,
              dotHeight: 6,
              dotWidth: 6,
              radius: 3,
              expansionFactor: 20 / 6,
            ),
          ),
        ),
      ],
    );
  }
}

import 'dart:ui' show FontFeature;

import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';

import 'home_constants.dart';

class _BannerData {
  const _BannerData({
    required this.imagePath,
    required this.label,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.actionLabel,
  });

  final String imagePath;
  final String label;
  final String eyebrow;
  final String title;
  final String description;
  final String actionLabel;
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

  // Keep this list in sync with the active (uncommented) promotional assets
  // registered in pubspec.yaml. Do not reference the retired 2D artwork.
  static const _banners = [
    _BannerData(
      imagePath: 'assets/images/premium_full_body_checkup.png',
      label: 'Full body checkup',
      eyebrow: 'PREVENTIVE HEALTH',
      title: 'A clearer view of your health',
      description: 'Explore comprehensive preventive checkups.',
      actionLabel: 'Explore checkups',
    ),
    _BannerData(
      imagePath: 'assets/images/premium_quick_reports.png',
      label: 'Quick reports',
      eyebrow: 'YOUR RESULTS, SIMPLIFIED',
      title: 'Your reports, in one place',
      description: 'Find your results whenever you need them.',
      actionLabel: 'View reports',
    ),
    _BannerData(
      imagePath: 'assets/images/premium_health_plus.png',
      label: 'Health and family care',
      eyebrow: 'CARE FOR EVERYDAY',
      title: 'Make room for better health',
      description: 'Browse tests for you and your family.',
      actionLabel: 'Explore tests',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bannerWidth = (screenWidth - 40).clamp(280.0, 720.0).toDouble();
    final bannerHeight = (bannerWidth * .56).clamp(178.0, 226.0).toDouble();
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // Keep decode memory bounded independently of the phone's advertised
    // density. This does not change the visible banner dimensions or motion.
    final imagePixelRatio = pixelRatio.clamp(1.0, 2.0).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Health, made simpler',
                      style: HomeTextStyles.sectionTitle,
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Checkups, reports and everyday essentials.',
                      style: TextStyle(
                        color: HomeColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '0${_currentIndex + 1}',
                style: const TextStyle(
                  color: HomeColors.secondaryDark,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Container(
                  width: 1,
                  height: 11,
                  color: HomeColors.border,
                ),
              ),
              Text(
                '0${_banners.length}',
                style: const TextStyle(
                  color: HomeColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        Semantics(
          label: 'Promotional banner carousel',
          child: CarouselSlider.builder(
            itemCount: _banners.length,
            options: CarouselOptions(
              height: bannerHeight,
              viewportFraction: 1,
              // Keep the existing automatic slide rotation and looping.
              // The per-slide repaint boundary and bounded image decode are
              // retained so the motion does not repaint the whole home feed.
              autoPlay: true,
              autoPlayInterval: const Duration(seconds: 5),
              autoPlayAnimationDuration: const Duration(milliseconds: 620),
              autoPlayCurve: Curves.easeInOutCubic,
              enableInfiniteScroll: true,
              pauseAutoPlayOnTouch: true,
              onPageChanged: (index, reason) {
                if (_currentIndex != index) {
                  setState(() => _currentIndex = index);
                }
              },
              scrollPhysics: const BouncingScrollPhysics(),
            ),
            itemBuilder: (context, index, realIndex) {
              final banner = _banners[index];

              return RepaintBoundary(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _PromoBannerCard(
                    data: banner,
                    cacheWidth: (bannerWidth * imagePixelRatio).round(),
                    cacheHeight: (bannerHeight * imagePixelRatio).round(),
                    onTap: widget.onBannerTap == null
                        ? null
                        : () => widget.onBannerTap!(index),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Semantics(
            label:
                'Carousel indicator, page ${_currentIndex + 1} of ${_banners.length}',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(_banners.length, (index) {
                final isActive = index == _currentIndex;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  width: isActive ? 22 : 6,
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: isActive
                        ? HomeColors.secondary
                        : const Color(0xFFDCE4EF),
                    borderRadius: BorderRadius.circular(99),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}

class _PromoBannerCard extends StatelessWidget {
  const _PromoBannerCard({
    required this.data,
    required this.cacheWidth,
    required this.cacheHeight,
    required this.onTap,
  });

  final _BannerData data;
  final int cacheWidth;
  final int cacheHeight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);

    return Semantics(
      button: onTap != null,
      label: '${data.label}. ${data.title}. ${data.actionLabel}.',
      child: Material(
        color: const Color(0xFFF7F9FC),
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: HomeColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x100F2D45),
                  blurRadius: 16,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  data.imagePath,
                  fit: BoxFit.cover,
                  alignment: Alignment.centerRight,
                  cacheWidth: cacheWidth,
                  cacheHeight: cacheHeight,
                  filterQuality: FilterQuality.low,
                  errorBuilder: (context, error, stackTrace) {
                    return const ColoredBox(color: Color(0xFFF1F5FA));
                  },
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0xFFFFFCFA),
                        Color(0xF2F7F9FC),
                        Color(0xC9F3F6FB),
                        Color(0x00F3F6FB),
                      ],
                      stops: [0, .43, .68, 1],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(17, 16, 14, 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: .66,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            data.eyebrow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: HomeColors.secondaryDark,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.05,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            data.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: HomeColors.navy,
                              fontSize: 20,
                              height: 1.12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.55,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            data.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: HomeColors.textSecondary,
                              fontSize: 11.5,
                              height: 1.32,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  data.actionLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: HomeColors.primaryDark,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                color: HomeColors.primaryDark,
                                size: 15,
                              ),
                            ],
                          ),
                        ],
                      ),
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

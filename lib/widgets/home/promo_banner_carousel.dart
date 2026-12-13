import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import 'home_constants.dart';

class _BannerData {
  const _BannerData({
    required this.imagePath,
    required this.label,
    this.eyebrow,
    this.title,
    this.description,
    this.actionLabel,
    this.isArtwork = false,
  });

  final String imagePath;
  final String label;
  final String? eyebrow;
  final String? title;
  final String? description;
  final String? actionLabel;
  final bool isArtwork;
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

  // Use only the uncommented image assets already registered in pubspec.yaml.
  // The photographic assets have clear space on the left for copy; the
  // diabetes creative already contains its own headline and call to action.
  static const _banners = [
    _BannerData(
      imagePath: 'assets/images/premium_full_body_checkup.png',
      label: 'Full body checkup',
      eyebrow: 'PREVENTIVE HEALTH',
      title: 'A clearer picture of your health',
      description: 'Explore full body checkups, made simple.',
      actionLabel: 'Explore checkups',
    ),
    _BannerData(
      imagePath: 'assets/images/diabetes_screening_banner.jpeg',
      label: 'Diabetes screening',
      isArtwork: true,
    ),
    _BannerData(
      imagePath: 'assets/images/premium_quick_reports.png',
      label: 'Quick reports',
      eyebrow: 'YOUR RESULTS, SIMPLIFIED',
      title: 'Your reports, all in one place',
      description: 'Find your test results whenever you need them.',
      actionLabel: 'View reports',
    ),
    _BannerData(
      imagePath: 'assets/images/premium_health_plus.png',
      label: 'Health and family care',
      eyebrow: 'CARE THAT STAYS CLOSE',
      title: 'Make your health a priority',
      description: 'Choose a checkup that fits your needs.',
      actionLabel: 'Browse tests',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bannerWidth = (screenWidth - 40).clamp(280.0, 720.0).toDouble();
    final bannerHeight = (bannerWidth * 9 / 16).clamp(180.0, 320.0).toDouble();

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
                      'Explore health essentials',
                      style: HomeTextStyles.sectionTitle,
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Thoughtful care for every step.',
                      style: TextStyle(
                        color: HomeColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${_currentIndex + 1} / ${_banners.length}',
                style: const TextStyle(
                  color: HomeColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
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
              autoPlay: true,
              autoPlayInterval: const Duration(seconds: 5),
              autoPlayAnimationDuration: const Duration(milliseconds: 650),
              autoPlayCurve: Curves.easeInOutCubic,
              enableInfiniteScroll: true,
              pauseAutoPlayOnTouch: true,
              onPageChanged: (index, reason) {
                setState(() => _currentIndex = index);
              },
              scrollPhysics: const BouncingScrollPhysics(),
            ),
            itemBuilder: (context, index, realIndex) {
              final banner = _banners[index];

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _PromoBannerCard(
                  data: banner,
                  cacheWidth:
                      (bannerWidth * MediaQuery.devicePixelRatioOf(context))
                          .round(),
                  cacheHeight:
                      (bannerHeight * MediaQuery.devicePixelRatioOf(context))
                          .round(),
                  onTap: widget.onBannerTap == null
                      ? null
                      : () => widget.onBannerTap!(index),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 11),
        Center(
          child: Semantics(
            label:
                'Carousel indicator, page ${_currentIndex + 1} of ${_banners.length}',
            child: AnimatedSmoothIndicator(
              activeIndex: _currentIndex,
              count: _banners.length,
              effect: const ExpandingDotsEffect(
                activeDotColor: HomeColors.primary,
                dotColor: Color(0xFFD7E1F0),
                dotHeight: 6,
                dotWidth: 6,
                radius: 3,
                expansionFactor: 3,
                spacing: 6,
              ),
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
    final radius = BorderRadius.circular(21);

    return Semantics(
      button: onTap != null,
      label: data.isArtwork
          ? '${data.label}. Book your test.'
          : '${data.label}. ${data.title}. ${data.actionLabel}.',
      child: Material(
        color: Colors.white,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Ink(
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: const Color(0xFFE0E9F6)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x10142B52),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  data.imagePath,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  cacheWidth: cacheWidth,
                  cacheHeight: cacheHeight,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (context, error, stackTrace) {
                    return const ColoredBox(color: HomeColors.primarySoft);
                  },
                ),
                if (!data.isArtwork) ...[
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color(0xF5FFFFFF),
                          Color(0xE6FFFFFF),
                          Color(0xA8FFFFFF),
                          Color(0x00FFFFFF),
                        ],
                        stops: [0, .43, .66, 1],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(17, 15, 15, 15),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: .68,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              data.eyebrow ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: HomeColors.primary,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .85,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              data.title ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: HomeColors.navy,
                                fontSize: 18,
                                height: 1.12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.35,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              data.description ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: HomeColors.textSecondary,
                                fontSize: 10.5,
                                height: 1.3,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 11),
                            Container(
                              height: 30,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 11),
                              decoration: BoxDecoration(
                                color: HomeColors.primary,
                                borderRadius: BorderRadius.circular(99),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x242563EB),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    data.actionLabel ?? 'Explore',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    color: Colors.white,
                                    size: 13,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

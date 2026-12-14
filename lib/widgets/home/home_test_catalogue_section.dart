import 'package:flutter/material.dart';

import '../../models/medical_test.dart';
import '../medical_test_catalog/medical_test_catalog_widgets.dart';
import 'home_constants.dart';

/// A compact, category-led catalogue preview placed directly below the
/// Health concerns section. Each group exposes several real catalogue items;
/// the category heading opens the complete list for that group.
class HomeTestCatalogueSection extends StatelessWidget {
  const HomeTestCatalogueSection({
    required this.isLoading,
    required this.onRetry,
    required this.onTestTap,
    required this.onCategoryTap,
    required this.onAllCategoriesTap,
    this.feed,
    this.error,
    super.key,
  });

  final HomeMedicalTestFeed? feed;
  final bool isLoading;
  final Object? error;
  final VoidCallback onRetry;
  final ValueChanged<MedicalTest> onTestTap;
  final ValueChanged<String> onCategoryTap;
  final VoidCallback onAllCategoriesTap;

  @override
  Widget build(BuildContext context) {
    final currentFeed = feed;

    return Container(
      key: const ValueKey('home-test-catalogue-section'),
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CatalogueHeading(onAllCategoriesTap: onAllCategoriesTap),
          const SizedBox(height: 14),
          if (isLoading && currentFeed == null)
            const _CatalogueLoading()
          else if (currentFeed == null && error != null)
            _CatalogueMessage(
              message: 'The catalogue could not be loaded.',
              actionLabel: 'Try again',
              onAction: onRetry,
            )
          else if (currentFeed == null || currentFeed.categories.isEmpty)
            _CatalogueMessage(
              message: 'No test categories are available right now.',
              actionLabel: 'Retry',
              onAction: onRetry,
            )
          else
            for (var index = 0;
                index < currentFeed.categories.length;
                index++) ...[
              if (index > 0)
                const Padding(
                  padding: EdgeInsets.only(top: 13),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: HomeColors.borderLight,
                  ),
                ),
              _CatalogueCategoryGroup(
                category: currentFeed.categories[index],
                onCategoryTap: onCategoryTap,
                onTestTap: onTestTap,
              ),
            ],
        ],
      ),
    );
  }
}

class _CatalogueHeading extends StatelessWidget {
  const _CatalogueHeading({required this.onAllCategoriesTap});

  final VoidCallback onAllCategoriesTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TEST CATALOGUE',
                style: TextStyle(
                  color: HomeColors.secondaryDark,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Explore diagnostic tests',
                style: TextStyle(
                  color: HomeColors.navy,
                  fontSize: 20,
                  height: 1.12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.35,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Routine and specialised options, grouped by category.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: HomeColors.textSecondary,
                  fontSize: 11.5,
                  height: 1.35,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        TextButton(
          onPressed: onAllCategoriesTap,
          style: TextButton.styleFrom(
            foregroundColor: HomeColors.primaryDark,
            backgroundColor: HomeColors.primarySoft,
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'All tests',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(width: 4),
              Icon(Icons.arrow_forward_rounded, size: 13),
            ],
          ),
        ),
      ],
    );
  }
}

class _CatalogueCategoryGroup extends StatelessWidget {
  const _CatalogueCategoryGroup({
    required this.category,
    required this.onCategoryTap,
    required this.onTestTap,
  });

  final HomeMedicalTestCategory category;
  final ValueChanged<String> onCategoryTap;
  final ValueChanged<MedicalTest> onTestTap;

  @override
  Widget build(BuildContext context) {
    final visibleTests = category.tests.take(3).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          label: 'Browse all ${category.name}',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey('home-catalogue-category-${category.name}'),
              onTap: () => onCategoryTap(category.name),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: MedicalCategoryIllustration(
                        category: category.name,
                        color: HomeColors.secondaryDark,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            category.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: HomeColors.textPrimary,
                              fontSize: 15,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${category.totalCount} listed',
                            style: const TextStyle(
                              color: HomeColors.textSecondary,
                              fontSize: 10.5,
                              height: 1.2,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: HomeColors.textMuted,
                      size: 21,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        for (var index = 0; index < visibleTests.length; index++) ...[
          if (index > 0)
            const Padding(
              padding: EdgeInsets.only(left: 45),
              child: Divider(
                height: 1,
                thickness: 1,
                color: HomeColors.borderLight,
              ),
            ),
          _CatalogueTestRow(
            test: visibleTests[index],
            onTap: () => onTestTap(visibleTests[index]),
          ),
        ],
      ],
    );
  }
}

class _CatalogueTestRow extends StatelessWidget {
  const _CatalogueTestRow({required this.test, required this.onTap});

  final MedicalTest test;
  final VoidCallback onTap;

  String? get _metadata {
    final details = <String>[];
    final count = test.parameterCount;
    if (count != null && count > 0) details.add('$count parameters');

    final reportingTime = test.reportingTime?.trim();
    if (reportingTime != null && reportingTime.isNotEmpty) {
      details.add(reportingTime);
    }

    if (details.isEmpty) {
      final sample = test.sampleSourceLabel?.trim();
      if (sample != null && sample.isNotEmpty) details.add(sample);
    }

    return details.isEmpty ? null : details.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final metadata = _metadata;
    final collectionIcon = test.labVisitRequired
        ? Icons.apartment_rounded
        : test.homeCollectionAvailable
            ? Icons.home_work_outlined
            : Icons.info_outline_rounded;
    final collectionColor = test.homeCollectionAvailable &&
            !test.labVisitRequired
        ? HomeColors.secondaryDark
        : HomeColors.textMuted;

    return Semantics(
      button: true,
      label: '${test.displayName}, ${test.priceSemanticsLabel}, '
          '${test.collectionLabel}. View test details.',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('home-catalogue-test-${test.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          splashColor: HomeColors.primary.withValues(alpha: .055),
          highlightColor: HomeColors.primary.withValues(alpha: .025),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(45, 10, 1, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        test.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: HomeColors.textPrimary,
                          fontSize: 13.1,
                          height: 1.22,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.08,
                        ),
                      ),
                      if (metadata != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          metadata,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: HomeColors.textSecondary,
                            fontSize: 10.4,
                            height: 1.2,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (test.sellingPrice != null)
                      Text(
                        test.priceLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: HomeColors.primaryDark,
                          fontSize: 13.2,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.12,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: test.collectionLabel,
                          child: Icon(
                            collectionIcon,
                            size: 13,
                            color: collectionColor,
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: HomeColors.textMuted,
                          size: 10,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogueLoading extends StatelessWidget {
  const _CatalogueLoading();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var group = 0; group < 3; group++) ...[
          if (group > 0)
            const Divider(height: 1, color: HomeColors.borderLight),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                _SkeletonLine(width: 34, height: 34, radius: 11),
                SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SkeletonLine(width: 138, height: 13, radius: 4),
                      SizedBox(height: 6),
                      _SkeletonLine(width: 66, height: 9, radius: 3),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (var row = 0; row < 2; row++)
            const Padding(
              padding: EdgeInsets.fromLTRB(45, 9, 16, 9),
              child: Row(
                children: [
                  Expanded(
                    child: _SkeletonLine(height: 12, radius: 4),
                  ),
                  SizedBox(width: 30),
                  _SkeletonLine(width: 42, height: 12, radius: 4),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({
    required this.height,
    required this.radius,
    this.width,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFEFF2F5),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _CatalogueMessage extends StatelessWidget {
  const _CatalogueMessage({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: HomeColors.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
          TextButton(
            onPressed: onAction,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

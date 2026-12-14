import 'package:flutter/material.dart';

import '../../models/medical_test.dart';
import '../medical_test_catalog/medical_test_catalog_widgets.dart';
import 'home_constants.dart';

/// A focused home catalogue: browse categories horizontally, then see a short
/// list of real tests in one calm, easy-to-scan surface.
class HomeTestCatalogueSection extends StatefulWidget {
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
  State<HomeTestCatalogueSection> createState() =>
      _HomeTestCatalogueSectionState();
}

class _HomeTestCatalogueSectionState extends State<HomeTestCatalogueSection> {
  String? _selectedCategoryName;

  void _selectCategory(String category) {
    if (_selectedCategoryName == category) return;
    setState(() => _selectedCategoryName = category);
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        widget.feed?.categories ?? const <HomeMedicalTestCategory>[];
    final selectedCategory = categories.isEmpty
        ? null
        : categories.cast<HomeMedicalTestCategory?>().firstWhere(
            (category) => category?.name == _selectedCategoryName,
            orElse: () => categories.first,
          );

    return Container(
      key: const ValueKey('home-test-catalogue-section'),
      width: double.infinity,
      color: HomeColors.background,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CatalogueHeading(onAllCategoriesTap: widget.onAllCategoriesTap),
          const SizedBox(height: 15),
          if (widget.isLoading && widget.feed == null)
            const _CatalogueLoading()
          else if (widget.feed == null && widget.error != null)
            _CatalogueMessage(
              message: 'The test catalogue could not be loaded.',
              actionLabel: 'Try again',
              onAction: widget.onRetry,
            )
          else if (categories.isEmpty)
            _CatalogueMessage(
              message: 'No test categories are available right now.',
              actionLabel: 'Retry',
              onAction: widget.onRetry,
            )
          else ...[
            _CategorySelector(
              categories: categories,
              selectedCategoryName: selectedCategory!.name,
              onSelect: _selectCategory,
            ),
            const SizedBox(height: 13),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final offset = Tween<Offset>(
                  begin: const Offset(0, .025),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: offset, child: child),
                );
              },
              child: _CategoryPreviewCard(
                key: ValueKey('home-catalogue-preview-\u0024{selectedCategory.name}'),
                category: selectedCategory,
                onCategoryTap: widget.onCategoryTap,
                onTestTap: widget.onTestTap,
              ),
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
                  letterSpacing: 1.05,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Browse diagnostic tests',
                style: TextStyle(
                  color: HomeColors.navy,
                  fontSize: 20,
                  height: 1.12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.35,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Choose a category to explore available tests.',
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
        const SizedBox(width: 8),
        TextButton(
          onPressed: onAllCategoriesTap,
          style: TextButton.styleFrom(
            foregroundColor: HomeColors.primaryDark,
            backgroundColor: HomeColors.primarySoft,
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 10),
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
                  fontSize: 10.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(width: 3),
              Icon(Icons.arrow_forward_rounded, size: 13),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategorySelector extends StatelessWidget {
  const _CategorySelector({
    required this.categories,
    required this.selectedCategoryName,
    required this.onSelect,
  });

  final List<HomeMedicalTestCategory> categories;
  final String selectedCategoryName;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        key: const ValueKey('home-catalogue-category-selector'),
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final selected = category.name == selectedCategoryName;
          final style = medicalTestCategoryStyle(category.name);

          return _CategoryChip(
            category: category,
            selected: selected,
            icon: style.icon,
            onTap: () => onSelect(category.name),
          );
        },
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  final HomeMedicalTestCategory category;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground =
        selected ? HomeColors.primaryDark : HomeColors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: '\u0024{category.name}, \u0024{category.totalCount} tests',
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(
          end: selected ? HomeColors.primarySoft : Colors.white,
        ),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        builder: (context, backgroundColor, child) {
          return Material(
            color: backgroundColor ?? Colors.white,
            borderRadius: BorderRadius.circular(99),
            child: child,
          );
        },
        child: InkWell(
          key: ValueKey('home-catalogue-category-\u0024{category.name}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(99),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: selected
                    ? const Color(0xFFC9D9EC)
                    : HomeColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 142),
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 11.2,
                      height: 1,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w600,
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

class _CategoryPreviewCard extends StatelessWidget {
  const _CategoryPreviewCard({
    required this.category,
    required this.onCategoryTap,
    required this.onTestTap,
    super.key,
  });

  final HomeMedicalTestCategory category;
  final ValueChanged<String> onCategoryTap;
  final ValueChanged<MedicalTest> onTestTap;

  @override
  Widget build(BuildContext context) {
    final visibleTests = category.tests.take(3).toList(growable: false);
    final categoryStyle = medicalTestCategoryStyle(category.name);

    return Container(
      key: key,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: HomeColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x070F2D59),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 11, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: categoryStyle.soft,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: categoryStyle.accent.withValues(alpha: .12),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    categoryStyle.icon,
                    color: categoryStyle.accent,
                    size: 17,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '\u0024{category.totalCount} tests',
                        style: const TextStyle(
                          color: HomeColors.navy,
                          fontSize: 12,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Available to book',
                        style: TextStyle(
                          color: HomeColors.textSecondary,
                          fontSize: 10.2,
                          height: 1.15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const ValueKey('home-catalogue-view-category'),
                  onPressed: () => onCategoryTap(category.name),
                  style: TextButton.styleFrom(
                    foregroundColor: HomeColors.primary,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View category',
                        style: TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(Icons.arrow_outward_rounded, size: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: HomeColors.borderLight),
          if (visibleTests.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Tests in this category will appear here.',
                style: TextStyle(
                  color: HomeColors.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            )
          else
            for (var index = 0; index < visibleTests.length; index++) ...[
              if (index > 0)
                const Padding(
                  padding: EdgeInsets.only(left: 15),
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
      ),
    );
  }
}

class _CatalogueTestRow extends StatelessWidget {
  const _CatalogueTestRow({required this.test, required this.onTap});

  final MedicalTest test;
  final VoidCallback onTap;

  String? get _metadata {
    final count = test.parameterCount;
    if (count != null && count > 0) return '\u0024count parameters';

    final sample = test.sampleSourceLabel?.trim();
    if (sample != null && sample.isNotEmpty) return sample;

    final reportingTime = test.reportingTime?.trim();
    if (reportingTime != null && reportingTime.isNotEmpty) {
      return reportingTime;
    }

    return null;
  }

  String get _collectionCaption {
    if (test.labVisitRequired) return 'Lab visit';
    if (test.homeCollectionAvailable) return 'Home collection';
    return 'Check availability';
  }

  @override
  Widget build(BuildContext context) {
    final collectionIcon = test.labVisitRequired
        ? Icons.apartment_outlined
        : test.homeCollectionAvailable
            ? Icons.home_outlined
            : Icons.info_outline_rounded;
    final collectionColor = test.homeCollectionAvailable &&
            !test.labVisitRequired
        ? HomeColors.secondaryDark
        : HomeColors.textMuted;

    return Semantics(
      button: true,
      label: '\u0024{test.displayName}, \u0024{test.priceSemanticsLabel}, '
          '\u0024{test.collectionLabel}. View test details.',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('home-catalogue-test-\u0024{test.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          splashColor: HomeColors.primary.withValues(alpha: .055),
          highlightColor: HomeColors.primary.withValues(alpha: .025),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 11, 13, 11),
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
                          fontSize: 13.2,
                          height: 1.22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.08,
                        ),
                      ),
                      if (_metadata != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _metadata!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: HomeColors.textSecondary,
                            fontSize: 10.5,
                            height: 1.2,
                            fontWeight: FontWeight.w500,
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
                    Text(
                      test.priceLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: HomeColors.primaryDark,
                        fontSize: test.sellingPrice == null ? 9.8 : 13.2,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Tooltip(
                      message: test.collectionLabel,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            collectionIcon,
                            size: 11.5,
                            color: collectionColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _collectionCaption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: collectionColor,
                              fontSize: 9.1,
                              height: 1.1,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 1),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: HomeColors.textMuted,
                            size: 16,
                          ),
                        ],
                      ),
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var index = 0; index < 3; index++) ...[
              if (index > 0) const SizedBox(width: 8),
              Container(
                width: index == 0 ? 104 : 82,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: HomeColors.borderLight),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 13),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: HomeColors.border),
          ),
          child: Column(
            children: [
              for (var index = 0; index < 3; index++) ...[
                if (index > 0)
                  const Divider(height: 17, color: HomeColors.borderLight),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SkeletonLine(width: 150, height: 12),
                          const SizedBox(height: 6),
                          _SkeletonLine(width: 84, height: 9),
                        ],
                      ),
                    ),
                    const _SkeletonLine(width: 48, height: 12),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFEFF2F5),
        borderRadius: BorderRadius.circular(4),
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

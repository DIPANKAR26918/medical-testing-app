import 'package:flutter/material.dart';

import '../../models/medical_test.dart';
import '../medical_test_catalog/medical_test_catalog_widgets.dart';
import 'home_constants.dart';

class PopularTestsEditorial extends StatelessWidget {
  const PopularTestsEditorial({
    required this.tests,
    required this.onTestTap,
    required this.onSeeAll,
    super.key,
  });

  final List<MedicalTest> tests;
  final ValueChanged<MedicalTest> onTestTap;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (tests.isEmpty) return const SizedBox.shrink();

    final displayTests = tests.take(5).toList(growable: false);

    return Container(
      width: double.infinity,
      color: HomeColors.surfaceAlt,
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PopularTestsHeader(onSeeAll: onSeeAll),
          const SizedBox(height: 17),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(21),
              border: Border.all(color: HomeColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x080F2D59),
                  blurRadius: 18,
                  offset: Offset(0, 7),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Column(
                children: [
                  for (var index = 0; index < displayTests.length; index++) ...[
                    _PopularTestRow(
                      test: displayTests[index],
                      onTap: () => onTestTap(displayTests[index]),
                    ),
                    if (index != displayTests.length - 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 68, right: 14),
                        child: Container(
                          height: 1,
                          color: const Color(0xFFEDF1F7),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PopularTestsHeader extends StatelessWidget {
  const _PopularTestsHeader({required this.onSeeAll});

  final VoidCallback onSeeAll;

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
                'QUICK ACCESS',
                style: TextStyle(
                  color: HomeColors.accentDark,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.15,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Popular tests',
                style: TextStyle(
                  color: HomeColors.navy,
                  fontSize: 20,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.35,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Explore tests and see how each one can be collected.',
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
        Material(
          color: HomeColors.primarySoft,
          borderRadius: BorderRadius.circular(99),
          child: InkWell(
            onTap: onSeeAll,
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
      ],
    );
  }
}

class _PopularTestRow extends StatelessWidget {
  const _PopularTestRow({
    required this.test,
    required this.onTap,
  });

  final MedicalTest test;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasPrice = test.sellingPrice != null;
    final collectionIcon = test.labVisitRequired
        ? Icons.apartment_rounded
        : test.homeCollectionAvailable
        ? Icons.home_outlined
        : Icons.info_outline_rounded;

    final metadata = <String>[];
    final parameterCount = test.parameterCount;
    if (parameterCount != null && parameterCount > 0) {
      metadata.add('$parameterCount parameters');
    }
    final reportingTime = test.reportingTime?.trim();
    if (reportingTime != null && reportingTime.isNotEmpty) {
      metadata.add(reportingTime);
    }

    return Semantics(
      button: true,
      label: test.displayName +
          ', ' +
          test.priceSemanticsLabel +
          ', ' +
          test.collectionLabel +
          '. View test details.',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: HomeColors.primary.withValues(alpha: 0.06),
          highlightColor: HomeColors.primary.withValues(alpha: 0.025),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: HomeColors.secondarySoft,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: const Color(0xFFD9EAE4)),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: MedicalCategoryIllustration(
                    category: test.category,
                    color: HomeColors.secondary,
                  ),
                ),
                const SizedBox(width: 11),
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
                          fontSize: 14.2,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.12,
                        ),
                      ),
                      if (metadata.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          metadata.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: HomeColors.textSecondary,
                            fontSize: 10.8,
                            height: 1.2,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            collectionIcon,
                            size: 12,
                            color: test.homeCollectionAvailable &&
                                    !test.labVisitRequired
                                ? HomeColors.secondary
                                : HomeColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              test.collectionLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: test.homeCollectionAvailable &&
                                        !test.labVisitRequired
                                    ? HomeColors.secondaryDark
                                    : HomeColors.textSecondary,
                                fontSize: 10.6,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 78,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        test.priceLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: HomeColors.primaryDark,
                          fontSize: hasPrice ? 15 : 10.2,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: hasPrice ? -0.2 : 0,
                        ),
                      ),
                      const SizedBox(height: 7),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View',
                            style: TextStyle(
                              color: HomeColors.primary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 3),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: HomeColors.primary,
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
    );
  }
}

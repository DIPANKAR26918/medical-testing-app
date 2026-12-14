import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/models/medical_test.dart';
import 'package:medical_diagnostic_app/widgets/home/home_test_catalogue_section.dart';

void main() {
  testWidgets('category selector changes the visible test preview', (
    tester,
  ) async {
    String? openedCategory;
    String? openedTest;
    var openedAllTests = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeTestCatalogueSection(
              feed: _feed(),
              isLoading: false,
              onRetry: () {},
              onTestTap: (test) => openedTest = test.id,
              onCategoryTap: (category) => openedCategory = category,
              onAllCategoriesTap: () => openedAllTests = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Browse diagnostic tests'), findsOneWidget);
    expect(find.text('Blood Tests'), findsOneWidget);
    expect(find.text('Thyroid'), findsOneWidget);
    expect(find.text('31 tests'), findsOneWidget);
    expect(find.text('Available to book'), findsOneWidget);
    expect(find.text('Home collection'), findsNWidgets(2));
    expect(find.text('Complete Blood Count'), findsOneWidget);
    expect(find.text('Fasting Blood Glucose'), findsOneWidget);
    expect(find.text('TSH'), findsNothing);
    expect(find.text('Popular'), findsNothing);
    expect(find.text('20% off'), findsNothing);
    expect(
      find.byKey(const ValueKey('home-catalogue-preview-Blood Tests')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const ValueKey('home-catalogue-category-Thyroid')),
    );
    await tester.pumpAndSettle();

    expect(find.text('TSH'), findsOneWidget);
    expect(find.text('Complete Blood Count'), findsNothing);
    expect(find.text('8 tests'), findsOneWidget);
    expect(find.text('Home collection'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-catalogue-preview-Thyroid')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('home-catalogue-test-tsh')));
    expect(openedTest, 'tsh');

    await tester.tap(find.byKey(const ValueKey('home-catalogue-view-category')));
    expect(openedCategory, 'Thyroid');

    await tester.tap(find.text('All tests'));
    expect(openedAllTests, isTrue);
  });

  testWidgets('catalogue remains legible on a compact phone', (tester) async {
    tester.view.physicalSize = const Size(360, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final feed = HomeMedicalTestFeed(
      feedId: 'compact',
      generatedAt: DateTime.utc(2026, 12, 14),
      categories: [
        HomeMedicalTestCategory(
          name: 'Specialised Hormone and Fertility Investigations',
          totalCount: 8,
          tests: [
            _test(
              id: 'very-long',
              name: 'Comprehensive Endocrine and Reproductive Hormone Profile',
              commonName: null,
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeTestCatalogueSection(
              feed: feed,
              isLoading: false,
              onRetry: () {},
              onTestTap: (_) {},
              onCategoryTap: (_) {},
              onAllCategoriesTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Specialised Hormone and Fertility Investigations'),
      findsOneWidget,
    );
    expect(
      find.text('Comprehensive Endocrine and Reproductive Hormone Profile'),
      findsOneWidget,
    );
    expect(find.text('Home collection'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

HomeMedicalTestFeed _feed() {
  return HomeMedicalTestFeed(
    feedId: 'home-catalogue-test',
    generatedAt: DateTime.utc(2026, 12, 14),
    categories: [
      HomeMedicalTestCategory(
        name: 'Blood Tests',
        totalCount: 31,
        tests: [
          _test(
            id: 'cbc',
            name: 'Complete Blood Count',
            commonName: 'Complete Blood Count',
            mrp: 499,
            parameterCount: 24,
          ),
          _test(
            id: 'glucose',
            name: 'Fasting Blood Glucose',
            commonName: 'Fasting Blood Glucose',
            mrp: 299,
          ),
        ],
      ),
      HomeMedicalTestCategory(
        name: 'Thyroid',
        totalCount: 8,
        tests: [
          _test(
            id: 'tsh',
            name: 'Thyroid Stimulating Hormone',
            commonName: 'TSH',
            mrp: 399,
          ),
        ],
      ),
    ],
  );
}

MedicalTest _test({
  required String id,
  required String name,
  String? commonName,
  double? mrp,
  int? parameterCount,
}) {
  return MedicalTest.fromJson({
    'id': id,
    'name_sheet': name,
    'common_name': commonName,
    'category': 'Blood Tests',
    'test_type': 'individual',
    'mrp': mrp,
    'reporting_time': 'Same day',
    'parameter_count': parameterCount,
    'sample_source_label': 'Blood sample',
    'home_collection_available': true,
    'lab_visit_required': false,
    'special_handling_required': false,
    'is_popular': false,
    'included_parameters': <String>[],
    'gender': 'any',
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:medical_diagnostic_app/models/location_data.dart';
import 'package:medical_diagnostic_app/models/medical_parameter_guide.dart';
import 'package:medical_diagnostic_app/models/medical_test.dart';
import 'package:medical_diagnostic_app/screens/home_dashboard_screen.dart';
import 'package:medical_diagnostic_app/screens/medical_test_detail_screen.dart';
import 'package:medical_diagnostic_app/screens/prescription_review_screen.dart';
import 'package:medical_diagnostic_app/services/location_service.dart';
import 'package:medical_diagnostic_app/services/notification_service.dart';
import 'package:medical_diagnostic_app/widgets/banners.dart';
import 'package:medical_diagnostic_app/widgets/home/dual_action_strip.dart';
import 'package:medical_diagnostic_app/widgets/home/home_brand_footer.dart';
import 'package:medical_diagnostic_app/widgets/home/home_constants.dart';
import 'package:medical_diagnostic_app/widgets/home/home_service_actions.dart';
import 'package:medical_diagnostic_app/widgets/medical_test_catalog/home_medical_test_discovery.dart';
import 'package:medical_diagnostic_app/widgets/medical_test_catalog/medical_test_catalog_widgets.dart';
import 'package:medical_diagnostic_app/utils/app_time.dart';
import 'package:medical_diagnostic_app/utils/test_pricing.dart';
import 'package:medical_diagnostic_app/utils/validators_helpers.dart';

void main() {
  test('Home palette balances clinical blue with a warm supporting accent', () {
    expect(HomeColors.primary, isNot(HomeColors.secondary));
    expect(HomeColors.primary, isNot(HomeColors.accent));
    expect(HomeColors.secondary, isNot(HomeColors.accent));
    expect(HomeColors.secondary.blue, greaterThan(HomeColors.secondary.green));
    expect(HomeColors.secondary.green, greaterThan(HomeColors.secondary.red));
    expect(HomeColors.background.computeLuminance(), greaterThan(.9));
    expect(HomeColors.surfaceAlt.computeLuminance(), greaterThan(.85));
    expect(HomeColors.accentSoft.computeLuminance(), greaterThan(.85));
  });

  test('Prescription approval status opens the focused review flow', () {
    expect(shouldOpenPrescriptionReview('awaiting_user_approval'), isTrue);
    expect(shouldOpenPrescriptionReview('Awaiting User Approval'), isTrue);
    expect(shouldOpenPrescriptionReview('confirmed'), isFalse);
  });

  test(
    'Currency formatting uses Indian rupees without unnecessary decimals',
    () {
      expect(AppHelpers.formatCurrency(499), '₹499');
      expect(AppHelpers.formatCurrency(499.5), '₹499.50');
      expect(AppHelpers.formatCurrency(15499), '₹15,499');
      expect(AppHelpers.formatCurrency(1234567.5), '₹12,34,567.50');
    },
  );

  test('Test offer pricing applies 20 percent then the requested ending', () {
    expect(TestPricing.applyOfferEnding(2000), 1999);
    expect(TestPricing.applyOfferEnding(150), 149);
    expect(TestPricing.applyOfferEnding(1380), 1379);
    expect(TestPricing.applyOfferEnding(1379), 1379);

    expect(TestPricing.sellingPrice(2500), 1999);
    expect(TestPricing.sellingPrice(499), 399);
    expect(TestPricing.sellingPrice(70), 56);
    expect(TestPricing.sellingPrice(null), isNull);
  });

  test('Legacy UTC timeline timestamps render in Asia/Kolkata', () {
    final parsed = AppTime.parseUtc('2026-07-20T18:57:10.728661');

    expect(parsed, isNotNull);
    expect(parsed!.isUtc, isTrue);
    expect(parsed, DateTime.utc(2026, 7, 20, 18, 57, 10, 728, 661));
    expect(AppTime.formatKolkataFull(parsed), '21 Jul 2026, 12:27 AM IST');
  });

  test('Explicit UTC and Kolkata timestamps resolve to the same instant', () {
    final utc = AppTime.parseUtc('2026-07-20T18:57:10.728661Z');
    final kolkata = AppTime.parseUtc('2026-07-21T00:27:10.728661+05:30');

    expect(utc, isNotNull);
    expect(kolkata, utc);
    expect(AppTime.utcIsoString(kolkata!), endsWith('Z'));
  });

  test('LocationData round-trips through JSON', () {
    final location = LocationData(
      type: LocationType.precise,
      displayAddress: '123 Main Street',
      latitude: 12.34,
      longitude: 56.78,
      locationSource: 'map_pin',
      provider: 'google',
      providerPlaceId: 'test-place-id',
      accuracyMeters: 8.5,
      distanceFromDeviceMeters: 120,
      validationStatus: 'confirmed',
      updatedAt: DateTime.utc(2024, 1, 1),
    );

    final restored = LocationData.fromJson(location.toJson());

    expect(restored.displayAddress, '123 Main Street');
    expect(restored.latitude, 12.34);
    expect(restored.longitude, 56.78);
    expect(restored.isPrecise, isTrue);
    expect(restored.locationSource, 'map_pin');
    expect(restored.providerPlaceId, 'test-place-id');
    expect(restored.accuracyMeters, 8.5);
    expect(restored.distanceFromDeviceMeters, 120);
    expect(restored.validationStatus, 'confirmed');
  });

  test('Location cache and bootstrap markers are isolated per user', () {
    final firstCache = LocationService.cacheStorageKeyForUser('user-a');
    final secondCache = LocationService.cacheStorageKeyForUser('user-b');
    final firstBootstrap = LocationService.initialBootstrapStorageKeyForUser(
      'user-a',
    );
    final secondBootstrap = LocationService.initialBootstrapStorageKeyForUser(
      'user-b',
    );

    expect(firstCache, contains('user-a'));
    expect(firstCache, isNot(secondCache));
    expect(firstBootstrap, contains('user-a'));
    expect(firstBootstrap, isNot(secondBootstrap));
  });

  test('Prepared prescription notification opens the focused review', () {
    final target = PushNotificationTarget.fromData({
      'destination': 'prescription_review',
      'order_id': '42',
      'status': 'awaiting_user_approval',
    });

    expect(target.destination, PushNotificationDestination.prescriptionReview);
    expect(target.orderId, '42');
    expect(target.needsAuthenticatedLookup, isTrue);
  });

  test('Test recommendation notification opens the exact test', () {
    final target = PushNotificationTarget.fromData({
      'destination': 'test_details',
      'medical_test_id': '6f9619ff-8b86-4e95-9eaf-2f0f5f5d5e6a',
    });

    expect(target.destination, PushNotificationDestination.testDetails);
    expect(target.medicalTestId, '6f9619ff-8b86-4e95-9eaf-2f0f5f5d5e6a');
  });

  test('Legacy generic payload still resolves to its related order', () {
    final target = PushNotificationTarget.fromData({
      'route': '/notifications',
      'order_id': '91',
      'status': 'booking_requested',
    });

    expect(target.destination, PushNotificationDestination.orderDetails);
    expect(target.orderId, '91');
  });

  test('Explicit home destination cannot be overridden by attached data', () {
    final target = PushNotificationTarget.fromData({
      'destination': 'home',
      'order_id': '91',
    });

    expect(target.destination, PushNotificationDestination.home);
    expect(target.orderId, isNull);
  });

  test('MedicalTest parses Supabase values and formats its price', () {
    final test = MedicalTest.fromJson({
      'id': 'test-id',
      'name_sheet': 'Complete Blood Count',
      'common_name': 'CBC',
      'category': 'Blood Tests',
      'test_type': 'panel',
      'mrp': '499.00',
      'home_collection_available': true,
      'lab_visit_required': false,
      'special_handling_required': false,
      'is_popular': true,
      'included_parameters': ['Haemoglobin', 'Platelets'],
      'gender': 'any',
    });

    expect(test.displayName, 'CBC');
    expect(test.mrpLabel, '₹499');
    expect(test.sellingPrice, 399);
    expect(test.priceLabel, '₹399');
    expect(
      test.priceSemanticsLabel,
      'MRP ₹499, offer price ₹399',
    );
    expect(test.testTypeLabel, 'Test panel');
    expect(test.includedParameters, hasLength(2));
  });

  test('HomeMedicalTestFeed parses category modules', () {
    final feed = HomeMedicalTestFeed.fromJson({
      'feed_id': 'feed-id',
      'generated_at': '2026-07-14T17:21:53Z',
      'categories': [
        {
          'name': 'Kidney',
          'total_count': 8,
          'tests': [
            {
              'id': 'kidney-test',
              'name_sheet': 'Creatinine',
              'category': 'Kidney',
              'test_type': 'individual',
              'home_collection_available': true,
              'lab_visit_required': false,
              'special_handling_required': false,
              'is_popular': true,
              'included_parameters': <String>[],
              'gender': 'any',
            },
          ],
        },
      ],
    });

    expect(feed.feedId, 'feed-id');
    expect(feed.categories, hasLength(1));
    expect(feed.categories.single.totalCount, 8);
    expect(feed.categories.single.tests.single.displayName, 'Creatinine');
  });

  testWidgets('Medical test card presents key booking information', (
    tester,
  ) async {
    var tapped = false;
    final medicalTest = _catalogueTest();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              height: 210,
              child: MedicalTestCompactCard(
                test: medicalTest,
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('CBC'), findsOneWidget);
    expect(find.text('₹499'), findsOneWidget);
    expect(find.text('₹399'), findsOneWidget);
    expect(find.text('Same day'), findsOneWidget);
    expect(find.text('Popular'), findsOneWidget);

    await tester.tap(find.byType(MedicalTestCompactCard));
    expect(tapped, isTrue);
  });

  testWidgets('Medical test detail keeps essential facts above the fold', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: MedicalTestDetailScreen(test: _catalogueTest())),
    );
    await tester.pumpAndSettle();

    expect(find.text('CBC'), findsOneWidget);
    expect(find.text('₹499'), findsNWidgets(2));
    expect(find.text('₹399'), findsNWidgets(2));
    expect(find.text('20% off'), findsNothing);
    expect(find.text('Home collection'), findsOneWidget);
    expect(find.text('About this test'), findsOneWidget);
    expect(find.text('More information'), findsOneWidget);
    expect(find.text('Frequently booked by Testified users'), findsNothing);
    expect(find.text('Haemoglobin'), findsNothing);

    final parametersSection = find.text('Included parameters');
    await tester.ensureVisible(parametersSection);
    await tester.pumpAndSettle();
    await tester.tap(parametersSection);
    await tester.pumpAndSettle();

    expect(find.text('Haemoglobin'), findsOneWidget);
    expect(find.text('Platelets'), findsOneWidget);
  });

  testWidgets('Medical test detail exposes one focused booking action', (
    tester,
  ) async {
    var bookingRequested = false;

    await tester.pumpWidget(
      MaterialApp(
        home: MedicalTestDetailScreen(
          test: _catalogueTest(),
          onBook: () => bookingRequested = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('test-detail-booking-cta')),
      findsOneWidget,
    );
    expect(find.text('Payable'), findsOneWidget);
    expect(find.text('Book this test'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('test-detail-booking-cta')));
    expect(bookingRequested, isTrue);
  });

  testWidgets('Tapping a parameter opens its reviewed bottom-sheet guide', (
    tester,
  ) async {
    String? requestedParameter;

    await tester.pumpWidget(
      MaterialApp(
        home: MedicalTestDetailScreen(
          test: _catalogueTest(),
          parameterGuideLoader: (parameter) async {
            requestedParameter = parameter;
            return const MedicalParameterGuide(
              displayName: 'Haemoglobin',
              whatItIs: 'A protein in red blood cells that carries oxygen.',
              whyItMatters:
                  'It helps assess the blood’s oxygen-carrying capacity.',
              howToReadIt: 'Read it with the other blood-count measurements.',
              sourceLabel: 'MedlinePlus',
              sourceUrl: 'https://medlineplus.gov/',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final parametersSection = find.text('Included parameters');
    await tester.ensureVisible(parametersSection);
    await tester.tap(parametersSection);
    await tester.pumpAndSettle();

    final haemoglobin = find.byKey(const ValueKey('parameter-Haemoglobin'));
    await tester.ensureVisible(haemoglobin);
    await tester.tap(haemoglobin);
    await tester.pumpAndSettle();

    expect(requestedParameter, 'Haemoglobin');
    expect(find.text('About this parameter'), findsOneWidget);
    expect(find.text('What it is'), findsOneWidget);
    expect(find.text('Why this test checks it'), findsOneWidget);
    expect(find.text('What to remember'), findsOneWidget);
    expect(find.text('Medical source: MedlinePlus'), findsOneWidget);
  });

  testWidgets('Unreviewed parameters still open a safe explanation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MedicalTestDetailScreen(
          test: _catalogueTest(),
          parameterGuideLoader: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final parametersSection = find.text('Included parameters');
    await tester.ensureVisible(parametersSection);
    await tester.tap(parametersSection);
    await tester.pumpAndSettle();

    final platelets = find.byKey(const ValueKey('parameter-Platelets'));
    await tester.ensureVisible(platelets);
    await tester.tap(platelets);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'A source-backed explanation for this parameter is being prepared.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('One parameter alone cannot'), findsOneWidget);
  });

  test('Test catalogue uses one blue palette outside home', () {
    final bloodStyle = medicalTestCategoryStyle('Blood Tests');
    final liverStyle = medicalTestCategoryStyle('Liver Tests');
    final thyroidStyle = medicalTestCategoryStyle('Thyroid Tests');

    expect(bloodStyle.accent, const Color(0xFF2563EB));
    expect(liverStyle.accent, bloodStyle.accent);
    expect(thyroidStyle.soft, bloodStyle.soft);
    expect(thyroidStyle.tint, bloodStyle.tint);
  });

  test('Medical categories resolve to the supplied artwork', () {
    expect(
      medicalTestCategoryArtworkAsset('Blood Tests'),
      'assets/images/medical_categories/blood.webp',
    );
    expect(
      medicalTestCategoryArtworkAsset('Liver Function'),
      'assets/images/medical_categories/liver.webp',
    );
    expect(
      medicalTestCategoryArtworkAsset('Kidney & Urine'),
      'assets/images/medical_categories/kidney.webp',
    );
    expect(
      medicalTestCategoryArtworkAsset('Thyroid'),
      'assets/images/medical_categories/thyroid.webp',
    );
  });

  testWidgets('Home renders its core content while the feed loads', (
    tester,
  ) async {
    final feedCompleter = Completer<HomeMedicalTestFeed>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeDashboardScreen(
            onBookTest: () {},
            onViewReports: () {},
            onUploadPrescription: () {},
            onSearch: () {},
            onViewCategories: () {},
            homeFeedLoader: () => feedCompleter.future,
            profileLoader: () async => null,
            locationWidget: const SizedBox.shrink(),
          ),
        ),
      ),
    );

    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey('home-content')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-full-skeleton')), findsNothing);
    expect(find.text('Popular Tests'), findsNothing);
    expect(find.text('HOW IT WORKS'), findsNothing);

    feedCompleter.complete(_homeFeed('loaded-feed', 'Blood Tests'));
    await tester.pump();

    // Resolving the remote catalogue must not replace the already-rendered
    // home shell or produce a widget-build failure.
    expect(find.byKey(const ValueKey('home-content')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Discovery relies on pull-to-refresh instead of a refresh icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeMedicalTestDiscovery(
              feed: _homeFeed('feed-id', 'Kidney'),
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

    expect(find.text('Tests by health need'), findsOneWidget);
    expect(find.byTooltip('Refresh test recommendations'), findsNothing);
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.text('All tests'), findsOneWidget);
  });

  testWidgets('Care carousel opens prescription assist', (tester) async {
    var openedPrescription = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeBanner(
            onUploadPrescription: () => openedPrescription = true,
            onExploreTests: () {},
            onViewReports: () {},
          ),
        ),
      ),
    );

    expect(find.text('Upload once. Review every test.'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    await tester.tap(find.text('Upload prescription'));
    await tester.pump();

    expect(openedPrescription, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Service cards keep both booking paths and reports distinct', (
    tester,
  ) async {
    var openedTests = false;
    var openedPrescription = false;
    var openedReports = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: HomeServiceActions(
              onBookTest: () => openedTests = true,
              onUploadPrescription: () => openedPrescription = true,
              onViewReports: () => openedReports = true,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Choose a lab test'));
    await tester.tap(find.text('Book via prescription'));
    await tester.tap(find.text('Reports'));

    expect(openedTests, isTrue);
    expect(openedPrescription, isTrue);
    expect(openedReports, isTrue);
  });

  testWidgets('Home booking actions route to their separate flows', (
    tester,
  ) async {
    var openedTests = false;
    var openedPrescription = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: DualActionStrip(
              onBookTest: () => openedTests = true,
              onUploadPrescription: () => openedPrescription = true,
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('home-primary-booking-cta')),
      findsOneWidget,
    );
    expect(find.text('Have a prescription?'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Material && widget.color == HomeColors.accentSoft,
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Book a test'));
    await tester.pump();
    expect(openedTests, isTrue);

    await tester.tap(find.text('Upload'));
    await tester.pump();
    expect(openedPrescription, isTrue);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Home sign-off uses oversized editorial Made in India typography',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeBrandFooter(),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('home-brand-footer')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-brand-signoff-text')),
        findsOneWidget,
      );
      expect(find.text('Made in India,\nwith love.'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      final signoff = tester.widget<Text>(
        find.byKey(const ValueKey('home-brand-signoff-text')),
      );
      expect(signoff.style?.fontFamily, 'Lato');
      expect(signoff.style?.fontSize, 44);
      expect(signoff.style?.fontWeight, FontWeight.w900);
      expect(tester.takeException(), isNull);
    },
  );
}

HomeMedicalTestFeed _homeFeed(String feedId, String category) {
  return HomeMedicalTestFeed(
    feedId: feedId,
    generatedAt: DateTime.utc(2026, 7, 15),
    categories: [
      HomeMedicalTestCategory(
        name: category,
        totalCount: 1,
        tests: [_catalogueTest(category: category)],
      ),
    ],
  );
}

MedicalTest _catalogueTest({String category = 'Blood Tests'}) {
  return MedicalTest.fromJson({
    'id': 'test-id',
    'name_sheet': 'Complete Blood Count',
    'common_name': 'CBC',
    'category': category,
    'test_type': 'panel',
    'mrp': 499,
    'reporting_time': 'Same day',
    'sample_source_label': 'Blood sample',
    'purpose': 'Checks major blood-cell groups.',
    'preparation': 'No fasting is required.',
    'home_collection_available': true,
    'lab_visit_required': false,
    'special_handling_required': false,
    'is_popular': true,
    'parameter_count': 2,
    'included_parameters': ['Haemoglobin', 'Platelets'],
    'gender': 'any',
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/widgets/home/promo_banner_carousel.dart';

void main() {
  testWidgets('promo carousel uses active assets and forwards banner taps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? selectedBanner;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PromoBannerCarousel(
              onBannerTap: (index) => selectedBanner = index,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Health, made simpler'), findsOneWidget);
    expect(find.text('A clearer view of your health'), findsOneWidget);
    expect(find.text('Explore checkups'), findsOneWidget);

    final imagePaths = tester
        .widgetList<Image>(find.byType(Image))
        .map((image) {
          final provider = image.image;
          final assetProvider = provider is ResizeImage
              ? provider.imageProvider
              : provider;

          expect(
            assetProvider,
            isA<AssetImage>(),
            reason: 'The banner should be backed by a registered asset.',
          );
          return (assetProvider as AssetImage).assetName;
        })
        .toSet();

    expect(
      imagePaths,
      contains('assets/images/premium_full_body_checkup.png'),
    );
    expect(
      imagePaths,
      isNot(contains('assets/images/diabetes_screening_banner.jpeg')),
    );

    await tester.tap(find.text('Explore checkups'));
    await tester.pump();

    expect(selectedBanner, 0);
  });

  testWidgets('promo carousel automatically rotates and loops', (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PromoBannerCarousel(),
          ),
        ),
      ),
    );

    expect(find.text('A clearer view of your health'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);

    // The production carousel keeps its five-second autoplay cadence and
    // 620 ms transition. A later slide becoming active guards against the
    // animation being silently disabled again.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 620));

    expect(find.text('Your reports, in one place'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reports banner remains available by manual swipe', (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? selectedBanner;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PromoBannerCarousel(
              onBannerTap: (index) => selectedBanner = index,
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(PageView), const Offset(-360, 0));
    await tester.pumpAndSettle();

    expect(find.text('Your reports, in one place'), findsOneWidget);
    expect(find.text('View reports'), findsOneWidget);

    await tester.tap(find.text('View reports'));
    await tester.pump();

    expect(selectedBanner, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

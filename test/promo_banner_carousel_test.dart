import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/widgets/home/promo_banner_carousel.dart';

void main() {
  testWidgets('promo carousel shows the redesigned banner and forwards taps', (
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

    expect(find.text('Explore health essentials'), findsOneWidget);
    expect(find.text('A clearer picture of your health'), findsOneWidget);
    expect(find.text('Explore checkups'), findsOneWidget);

    await tester.tap(find.text('Explore checkups'));
    await tester.pump();

    expect(selectedBanner, 0);
  });
}

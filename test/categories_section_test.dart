import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/data/categories_data.dart';
import 'package:medical_diagnostic_app/widgets/home/categories_section.dart';

void main() {
  testWidgets('health concern cards present categories and forward taps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? selectedCategory;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.only(left: 20),
              child: CategoriesSection(
                onCategoryTap: (name) => selectedCategory = name,
                onViewAll: () {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Health concerns'), findsOneWidget);
    expect(find.text('View all'), findsOneWidget);
    expect(find.text('EXPLORE BY HEALTH NEED'), findsNothing);
    expect(
      find.text('Find tests grouped around what matters to you.'),
      findsNothing,
    );
    expect(find.text('Explore'), findsNothing);
    expect(find.byType(ColorFiltered), findsWidgets);
    expect(find.byType(CustomPaint), findsWidgets);

    final bloodCard = find.byKey(
      const ValueKey('health-concern-card-Blood Tests'),
    );
    expect(bloodCard, findsOneWidget);
    expect(tester.getSize(bloodCard), const Size(151, 145));

    await tester.tap(bloodCard);
    await tester.pump();

    expect(selectedCategory, 'Blood Tests');
  });

  testWidgets('category colour palette has visible colour distinction', (
    tester,
  ) async {
    expect(categories.length, greaterThan(1));
    final firstColor = categories.first['color'] as Color;
    final secondColor = categories[1]['color'] as Color;
    expect(firstColor, isNot(secondColor));
    expect(firstColor.computeLuminance(), lessThan(.75));
    expect(secondColor.computeLuminance(), lessThan(.75));
  });

  testWidgets('view all action opens the complete category list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var opened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.only(left: 20),
            child: CategoriesSection(onViewAll: () => opened = true),
          ),
        ),
      ),
    );

    await tester.tap(find.text('View all'));
    await tester.pump();

    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });
}

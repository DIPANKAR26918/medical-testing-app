import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/widgets/home/search_command_bar.dart';

void main() {
  testWidgets('home search hint keeps its rotating slide/fade animation', (
    tester,
  ) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchCommandBar(onTap: () => tapped = true),
        ),
      ),
    );

    expect(find.text('Search for CBC, Thyroid, Vitamin D...'), findsOneWidget);
    expect(find.byType(AnimatedSwitcher), findsOneWidget);

    // The hint still advances on its original 3.5-second cadence.
    await tester.pump(const Duration(milliseconds: 3500));
    expect(find.text('Search blood tests'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Search blood tests'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('home-search-command-bar')));
    expect(tapped, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

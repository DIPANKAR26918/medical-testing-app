import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medical_diagnostic_app/widgets/home/search_command_bar.dart';

void main() {
  testWidgets('home search hint stays static instead of animating on a timer', (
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

    const hint = 'Search tests, e.g. CBC, Thyroid, Vitamin D';
    expect(find.text(hint), findsOneWidget);

    // Advance well beyond the old 3.5-second timer interval. The hint must not
    // change or schedule a slide/fade transition while the home feed is idle.
    await tester.pump(const Duration(seconds: 14));

    expect(find.text(hint), findsOneWidget);
    expect(find.byType(AnimatedSwitcher), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('home-search-command-bar')));
    expect(tapped, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

import 'package:call_my_word/widgets/turn_timer_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The filled part of the bar, from 0 to 1, and its color.
  Future<(double, Color)> pumpBar(WidgetTester tester, double seconds) async {
    await tester.pumpWidget(MaterialApp(
      home: Align(
        child: TurnTimerBar(
          deadline: DateTime.now()
              .add(Duration(milliseconds: (seconds * 1000).round())),
        ),
      ),
    ));
    expect(tester.getSize(find.byType(TurnTimerBar)), const Size(800, 5));
    final box = find.byType(FractionallySizedBox);
    final fill = tester.widget<ColoredBox>(
        find.descendant(of: box, matching: find.byType(ColoredBox)));
    return (
      tester.widget<FractionallySizedBox>(box).widthFactor!,
      fill.color,
    );
  }

  testWidgets('runs out with the turn', (tester) async {
    expect((await pumpBar(tester, 75)).$1, 1);
    expect((await pumpBar(tester, 60)).$1, closeTo(1, 0.02));
    expect((await pumpBar(tester, 30)).$1, closeTo(0.5, 0.02));
    expect((await pumpBar(tester, -1)).$1, 0);
  });

  testWidgets('turns orange for the last 10 seconds', (tester) async {
    expect((await pumpBar(tester, 11.5)).$2, Colors.green);
    expect((await pumpBar(tester, 10)).$2, Colors.orange);
  });

  testWidgets('is empty between turns, at the same height', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Align(child: TurnTimerBar())));
    expect(tester.getSize(find.byType(TurnTimerBar)).height, 5);
    expect(find.byType(FractionallySizedBox), findsNothing);
  });
}

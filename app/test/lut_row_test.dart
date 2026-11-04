import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retrocam/main.dart';

/// LUT row, v40: dragging the row must move the thumb and the
/// percent label through the row's own state, and must report the
/// final value once on drag end, without the test having to drive
/// a whole Darkroom page.
void main() {
  testWidgets('dragging the LUT row moves the percent and reports on release', (
    tester,
  ) async {
    double? reportedEnd;
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LutIntensityRow(
            value: 1.0,
            onChanged: values.add,
            onChangeEnd: (v) => reportedEnd = v,
          ),
        ),
      ),
    );
    expect(find.text('100%'), findsOneWidget);
    // Drag from the row centre leftwards, over time so frames pump
    // mid-gesture like a real finger: the bar starts after the
    // 40px label, so the value must fall well below 1.0.
    await tester.timedDrag(
      find.byType(LutIntensityRow),
      const Offset(-100, 0),
      const Duration(milliseconds: 200),
    );
    await tester.pump();
    expect(find.text('100%'), findsNothing);
    expect(values.isNotEmpty, isTrue);
    expect(values.last, lessThan(0.9));
    expect(reportedEnd, isNotNull);
    expect(reportedEnd!, closeTo(values.last, 0.05));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:retrocam/main.dart';

void main() {
  testWidgets('Retro Cam opens iPhone-style viewfinder with top pill and camera button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3.0, 844 * 3.0);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const RetroCamApp());
    await tester.pump();
    expect(find.textContaining('PALETTE'), findsOneWidget);
    expect(find.text('CLASSIC SLR'), findsOneWidget);
    await tester.tap(find.byTooltip('Cameras'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.text('Slide 35'), findsOneWidget);
    expect(find.text('Classic SLR'), findsWidgets);
    // Camera init uses a 5s permission timeout in production code, so pump
    // past it before the test ends, otherwise flutter_test reports a
    // pending Timer at teardown. On a phone the permission dialog answers
    // long before the timeout.
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
  });
}

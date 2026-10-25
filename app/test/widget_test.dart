import 'package:flutter_test/flutter_test.dart';

import 'package:retrocam/main.dart';

void main() {
  testWidgets('Retro Cam opens viewfinder first with camera carousel',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RetroCamApp());
    await tester.pump();
    expect(find.text('Classic SLR'), findsWidgets);
    expect(find.text('Slide 35'), findsOneWidget);
  });
}
